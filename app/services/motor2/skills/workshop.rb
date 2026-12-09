# frozen_string_literal: true

# «Taller» — lo que el cliente pregunta de su equipo en el taller (Atención a clientes con el taller activo;
# Motor2::Functions::CustomerWorkshop):
#   estado_equipo      cómo va: etapa, fecha promesa, refacciones que se esperan, liga de su orden y la cotización
#                      por autorizar (la autoriza él en la liga; el agente nunca la aprueba). Si la fecha promesa ya
#                      pasó, lo pasa a una persona del taller (lo decide el código).
#   registrar_equipo   antes de agendar su entrada: el equipo (lo da de alta si es nuevo) y la falla; va en la cita.
#   anotar_lectura     el kilometraje u horas que dice (una lectura «whatsapp»: mueve los mantenimientos por uso).
#   reportar_garantia  «volvió a fallar»: si el último trabajo sigue en garantía, nota en esa orden y pasa al taller.
# Solo ve los equipos del cliente (o de su empresa): una placa ajena no da ningún dato.
#
#   skills.workshop = { 'on' => true, 'status' => true, 'booking' => true, 'readings' => true, 'warranty' => true,
#                       'overdue_handoff' => true, 'pickup' => 'L-V 9 a 18, Av. Juárez 10' }
class Motor2::Skills::Workshop < Motor2::Skills::Base
  include Motor2::Skills::WorkshopRecords

  EQUIPO = { type: 'string', description: 'Placa, serie o nombre del equipo, si dijo cuál' }.freeze
  NUMBER = { type: 'number' }.freeze
  AREA_NOTE = 'Es de su equipo en el taller: usa las herramientas del taller (estado_equipo, registrar_equipo, anotar_lectura, ' \
              'reportar_garantia) y contesta solo con lo que regresen. Si no puedes resolverlo con ellas, llama canalizar.'
  NO_ORDERS = 'No tiene equipos en el taller ahora. Si quiere traer uno, ofrécele agendar su entrada.'
  NOT_FOUND = 'No encontré ese equipo entre los suyos. No des datos de ningún otro equipo: pregúntale la placa o serie ' \
              'con la que lo dejó, o pásalo a una persona.'

  def self.key = 'workshop'

  def tools
    list = []
    list << fn('estado_equipo', 'Cómo va su equipo en el taller: etapa, fecha promesa, refacciones que se esperan, la liga ' \
                                'para seguirlo y la de la cotización por autorizar. Solo de los equipos de este cliente.',
               { equipo: EQUIPO })
    list << register_tool if booking?
    if setting(:readings)
      list << fn('anotar_lectura', 'Anota el kilometraje (o las horas de uso) que dice el cliente que trae su equipo.',
                 { equipo: EQUIPO, valor: NUMBER, confirmado: { type: 'boolean' } }, %w[valor])
    end
    if setting(:warranty)
      list << fn('reportar_garantia', 'Dice que su equipo volvió a fallar después de un trabajo del taller: revisa si sigue en garantía.',
                 { equipo: EQUIPO, falla: STR }, %w[falla])
    end
    list
  end

  def instructions
    lines = ['- TALLER: para «¿cómo va?», «¿ya está?» o «¿cuándo me lo dan?» usa estado_equipo y contesta SOLO con lo que ' \
             'regrese. No prometas otra fecha que la fecha promesa ni des precios que no estén en una cotización; para ' \
             'autorizar una cotización mándale su liga (ahí escoge qué autoriza).']
    lines << "  Si quiere traer su equipo: pídele placa o serie y la falla, llama registrar_equipo y luego #{entry_offer}." if booking?
    lines << '  Si te dice su kilometraje u horas de uso, anótalo con anotar_lectura.' if setting(:readings)
    lines << '  Si dice que volvió a fallar algo que ya le arreglaron, usa reportar_garantia.' if setting(:warranty)
    lines << "  Para recoger su equipo: #{pickup}." if pickup.present?
    lines.join("\n")
  end

  def call(name, args)
    case name
    when 'estado_equipo' then status(args['equipo'])
    when 'registrar_equipo' then register(args)
    when 'anotar_lectura' then reading(args)
    else warranty(args)
    end
  end

  private

  def register_tool
    kinds = types.map(&:name)
    props = { identificador: { type: 'string', description: 'Placa, serie o número económico' },
              tipo: kinds.any? ? { type: 'string', enum: kinds } : STR, marca: STR, modelo: STR,
              lectura: { type: 'number', description: 'Kilometraje u horas, si lo dijo' }, falla: STR }
    fn('registrar_equipo', 'Antes de agendar su entrada al taller: anota el equipo que va a traer y la falla.', props,
       %w[identificador falla])
  end

  def booking? = setting(:booking) == true && config.skill_on?(:appointments)

  def entry_offer
    Booking::AgentSettings.link_only?(config.skill('appointments')) ? 'mándale la liga de reservas' : 'ofrécele horarios'
  end

  def pickup = setting(:pickup).to_s.presence || config.function.try(:business_info, :business_coverage).to_s.first(300)

  def contact = @turn.conversation&.contact

  def account = config.account

  def types = @types ||= EquipmentType.where(account: account).active.order(:name).to_a

  # Los equipos del cliente y los de su empresa.
  def assets
    return CustomerAsset.none unless contact

    scope = account.customer_assets.active
    mine = scope.where(contact_id: contact.id)
    contact.organization_id ? mine.or(scope.where(organization_id: contact.organization_id)) : mine
  end

  def find_asset(text)
    list = assets.includes(:equipment_type).to_a
    return (list.one? ? list.first : nil) if text.blank?

    key = CustomerAsset.identifier_key(text)
    list.find { |a| a.identifier_key == key } || list.find { |a| named?(a, text.to_s.downcase.squish) }
  end

  def named?(asset, words) = asset.display_name.downcase.include?(words) || words.include?(asset.name.to_s.downcase)

  # ── Cómo va ──────────────────────────────────────────────────────────────────────────
  def status(text)
    return test_status if test?

    orders = open_orders
    if text.present?
      asset = find_asset(text)
      return { nota: NOT_FOUND } unless asset

      orders = orders.select { |o| o.customer_asset_id == asset.id }
    end
    orders.empty? ? { nota: NO_ORDERS } : sourced(status_result(orders))
  end

  def status_result(orders)
    late = orders.find(&:promise_overdue?)
    result = { equipos: orders.map { |o| order_row(o) } }
    result[:nota] = overdue!(late) if late && setting(:overdue_handoff)
    result
  end

  def open_orders
    CaseTicket.where(account_id: account.id, customer_asset_id: assets.select(:id)).where.not(status: %w[closed cancelled])
              .includes(:case_type, :case_type_column, customer_asset: :equipment_type).order(created_at: :desc).limit(5)
              .select(&:workshop?)
  end

  def order_row(order)
    { equipo: order.customer_asset.display_name, folio: order.folio,
      etapa: order.current_stage_column&.label || order.status, listo_para_recoger: order.status == 'resolved',
      fecha_promesa: order.due_at && Motor2::Skills::Appointments.label(order.due_at.in_time_zone(config.zone)),
      fecha_promesa_vencida: order.promise_overdue?, refacciones_pendientes: Workshop::Parts.pending_text(order).presence,
      liga_para_seguirlo: Workshop::Notifier.portal_url(order), cotizacion_por_autorizar: quote_url(order) }.compact
  end

  def quote_url(order)
    quote = Quote.where(origin_ticket_id: order.id, status: :sent).order(id: :desc).first
    quote && Quotes::Serializer.public_url(quote)
  end

  # La fecha promesa ya pasó: no se le promete otra; una persona del taller le escribe (lo decide el código).
  def overdue!(order)
    state['handoff_area'] = 'workshop'
    @turn.decide('handoff', "Taller: la fecha promesa de #{order.folio} ya pasó y el cliente pregunta cómo va.")
    'La fecha promesa ya pasó: discúlpate, dile en qué etapa va y que una persona del taller le escribe enseguida con ' \
      'la fecha nueva. No prometas ninguna fecha.'
  end

  # ── Garantía ─────────────────────────────────────────────────────────────────────────
  def warranty(args)
    fault = args['falla'].to_s.squish.first(1000)
    return test_warranty if test?

    asset = find_asset(args['equipo'])
    return { nota: NOT_FOUND } unless asset

    order = Workshop::Warranty.claim_for(asset, asset.meter_value)
    return out_of_warranty(asset) unless order

    claim!(order, asset, fault)
    { en_garantia: true, folio: order.folio, garantia_hasta: order.warranty.to_h['until_on'],
      nota: 'Dile que ese trabajo sigue en garantía y que una persona del taller le escribe para recibirlo. No le prometas nada más.' }
  end

  def out_of_warranty(asset)
    last = asset.case_tickets.where(status: :closed).order(closed_at: :desc).first
    until_on = last&.warranty.to_h&.dig('until_on')
    { en_garantia: false, garantia_vencio: until_on.presence,
      nota: "No está en garantía#{last ? '' : ' (no hay un trabajo anterior)'}: dile con amabilidad y ofrécele traerlo a revisar." }
  end

  def claim!(order, asset, fault)
    text = "El cliente reporta por la conversación que #{asset.display_name} volvió a fallar: #{fault}"
    order.case_events.create!(account: account, event_type: :internal_note, origin: :bot,
                              payload: { field: 'workshop_warranty', content: text })
    state['handoff_area'] = 'workshop'
    @turn.decide('handoff', "Taller: reclamo de garantía de #{order.folio}. #{fault}")
  end

  # ── Chat de prueba ───────────────────────────────────────────────────────────────────
  def test_status
    sourced({ prueba: true, equipos: [{ equipo: 'Vehículo · ABC-123 (de ejemplo)', folio: 'TLL-PRUEBA', etapa: 'En reparación',
                                        fecha_promesa: Motor2::Skills::Appointments.label(Time.current.in_time_zone(config.zone) + 1.day),
                                        refacciones_pendientes: 'Balatas delanteras' }] })
  end

  def test_warranty
    { prueba: true, en_garantia: true, folio: 'TLL-PRUEBA',
      nota: 'En la prueba: dile que sigue en garantía y que una persona del taller le escribe.' }
  end

  # Fechas, folios y ligas salieron de la herramienta: se pueden decir (Motor2::Runner#unsourced?).
  def sourced(result)
    @turn.seen << result.to_json
    @turn.evidence << "Taller: #{result.to_json}"
    result
  end
end
