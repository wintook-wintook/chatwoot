# frozen_string_literal: true

# «Taller» (Motor2::Skills::Workshop) — lo que el agente guarda: el equipo y la falla de la entrada al taller (van en la
# cita: Motor2::Skills::Appointments#meeting_attrs) y el kilometraje u horas que dice el cliente (lectura «whatsapp»).
# Usa #assets, #find_asset, #types, #contact y #account de la habilidad.
module Motor2::Skills::WorkshopRecords
  private

  # ── Entrada al taller ────────────────────────────────────────────────────────────────
  def register(args)
    ident = args['identificador'].to_s.squish.first(60)
    fault = args['falla'].to_s.squish.first(1000)
    return { error: 'Pídele la placa o serie del equipo.' } if ident.blank?
    return { error: 'Pregúntale qué falla tiene o qué servicio quiere.' } if fault.blank?

    asset = test? ? nil : entry_asset(ident, args)
    save_reading(asset, args['lectura']) if asset && args['lectura'].present?
    text = entry_text(asset, ident, args, fault)
    state['workshop_entry'] = text
    trace.event(:taller, text)
    { ok: true, nota: entry_next_step }
  end

  def entry_next_step
    return 'Ya quedó anotado: ahora mándale la liga de reservas (LIGA DE RESERVAS) para que elija cuándo traerlo.' if
      Booking::AgentSettings.link_only?(config.skill('appointments'))

    'Ya quedó anotado: ahora ofrécele horarios para traerlo (ver_horarios).'
  end

  # El suyo si ya está; uno nuevo si nadie lo tiene. Si es de otro cliente no se toca (se revisa al recibirlo).
  def entry_asset(ident, args)
    found = CustomerAsset.find_by_identifier(account, ident)
    return (assets.exists?(id: found.id) ? found : nil) if found

    contact && new_asset(ident, args)
  end

  def new_asset(ident, args)
    type = types.find { |t| t.name == args['tipo'] } || (types.one? ? types.first : nil)
    name = type&.name || args['tipo'].to_s.squish.first(200).presence || 'Equipo'
    CustomerAsset.create!(account: account, contact: contact, organization_id: contact.organization_id, equipment_type: type,
                          name: name, identifier: ident, brand: clip(args['marca']), model: clip(args['modelo']))
  end

  def clip(value) = value.to_s.squish.first(100).presence

  def entry_text(asset, ident, args, fault)
    what = asset&.display_name || [args['tipo'], ident].compact_blank.join(' · ')
    brand = [args['marca'], args['modelo']].compact_blank.join(' ').presence
    ["Equipo: #{what}", brand, args['lectura'].presence && "Lectura: #{args['lectura']}", "Falla: #{fault}"].compact.join(' · ')
  end

  # ── Kilometraje / horas ──────────────────────────────────────────────────────────────
  def reading(args)
    value = args['valor'].to_d
    return { error: 'Pídele el número (kilometraje u horas).' } unless value.positive?
    return { ok: true, prueba: true, nota: 'En la prueba no se guarda.' } if test?

    asset = find_asset(args['equipo'])
    problem = reading_problem(asset, value, args['confirmado'] == true)
    return { error: problem } if problem

    save_reading(asset, value)
    { ok: true, equipo: asset.display_name, lectura: "#{value.to_f} #{asset.equipment_type.meter_unit}" }
  end

  def reading_problem(asset, value, confirmed)
    return NOT_FOUND unless asset
    return 'Ese equipo no lleva kilometraje ni horas.' unless asset.equipment_type&.meter?
    return if confirmed || asset.meter_value.nil? || value >= asset.meter_value

    "Es menos que la última lectura (#{asset.meter_value.to_f} #{asset.equipment_type.meter_unit}): confírmaselo y vuelve a " \
      'llamar con confirmado.'
  end

  def save_reading(asset, value)
    return unless asset.equipment_type&.meter? && value.to_d.positive?

    EquipmentReading.create!(account: account, customer_asset: asset, value: value.to_d, read_at: Time.current, source: 'whatsapp')
  end
end
