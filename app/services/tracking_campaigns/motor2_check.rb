# frozen_string_literal: true

# Campaña con IA — la revisión antes de lanzar (pestaña «Pruébalo y lanza»): cada punto en verde, amarillo
# (aviso) o rojo (no deja lanzar).
#
#   TrackingCampaigns::Motor2Check.new(campaign).call → [{ key:, level: 'ok' | 'warning' | 'error', text: }]
#   #ready? → sin rojos
class TrackingCampaigns::Motor2Check
  def initialize(campaign)
    @campaign = campaign
    @brief = campaign.brief.to_h
    @touches = campaign.touches.to_h
  end

  # Cada parte por separado: si una truena, sale como aviso (con la causa en el log) y la revisión sigue.
  PARTS = %i[seller ai offer knowledge appointment audience channel list_items domain_items touch_items plan_whatsapp_flow
             plan_seller_templates plan_cost relay window validity plan_capacity reminders].freeze

  # Lo que pide la pantalla. sends: cuándo sale de verdad («lunes 14/12 a las 9:00»), nil si sale en cuanto se lanza.
  def report = { items: call, sends: dates.sends, asked: dates.asked }

  def call
    @call ||= PARTS.flat_map { |part| Array.wrap(safely(part)) }.compact
  end

  def knowledge = TrackingCampaigns::Motor2KnowledgeCheck.new(@campaign).call + TrackingCampaigns::Motor2FileCheck.new(@campaign).call

  def ready? = call.none? { |item| item[:level] == 'error' }

  private

  def item(key, level, text) = { key: key, level: level, text: text }

  def safely(part)
    send(part)
  rescue StandardError => e
    Rails.logger.error "[Motor2Check] campaña #{@campaign.id} · #{part}: #{e.class}: #{e.message}\n#{Array(e.backtrace).first(5).join("\n")}"
    item(:"#{part}_failed", 'warning',
         "No se pudo revisar «#{PART_NAMES.fetch(part, part)}» (#{e.message.to_s.first(120)}). Puedes lanzar; revísalo a mano.")
  end

  PART_NAMES = { domain_items: 'el dominio del correo', touch_items: 'los toques', knowledge: 'lo que sabe y sus archivos',
                 plan_whatsapp_flow: 'el flujo de WhatsApp', plan_seller_templates: 'las plantillas', plan_cost: 'el costo',
                 plan_capacity: 'la capacidad', list_items: 'la lista', reminders: 'los recordatorios' }.freeze

  %i[whatsapp_flow seller_templates cost capacity].each { |name| define_method(:"plan_#{name}") { plan.public_send(name) } }

  def seller
    agent = @campaign.tracking_template
    return item(:seller, 'error', 'Revisa cómo se presenta y cómo atiende la campaña.') unless agent && agent.archived_at.nil?

    name = agent.customer_display_name.presence
    item(:seller, 'ok', name ? "Atiende como «#{name}»." : 'Cómo atiende está listo.')
  end

  # Sin OpenAI en la cuenta el vendedor no puede contestar (ni escribir los toques sin texto).
  def ai
    return nil if Kontrolya::AiTrial.available?(@campaign.account)

    item(:ai, 'error', 'La cuenta no tiene la integración de OpenAI: el vendedor no podría contestar. Actívala en Integraciones.')
  end

  def plan = @plan ||= TrackingCampaigns::Motor2PlanCheck.new(@campaign, answers, attempts)

  def answers = @answers ||= @campaign.tracking_template&.motor2.to_h['answers'].to_h

  # «Le agenda la cita» necesita con quién: los calendarios del vendedor.
  def appointment
    return nil unless @brief['offer_goal'] == 'appointment' && %w[survey invite].exclude?(@brief['kind'])

    text = Booking::AgentSettings.type_text(@campaign.tracking_template&.motor2, @campaign.account) ||
           ('Agenda citas en los calendarios del vendedor.' if Array(answers['appointment_user_ids']).any?)
    return item(:appointment, 'ok', text) if text

    item(:appointment, 'error', 'La meta es agendar cita, pero no hay con quién: elige los calendarios en «Cuando le interesa».')
  end

  def offer
    case @brief['kind']
    when 'invite' then invite
    when 'renew' then item(:offer, 'ok', 'Recuerda los contratos por vencer (lo que le vence sale de cada contrato).')
    when 'survey'
      return item(:offer, 'error', 'Escribe al menos una pregunta de la encuesta.') if Array(@brief['survey_questions']).empty?

      item(:offer, 'ok', "Encuesta de #{@brief['survey_questions'].size} pregunta(s).")
    else [what_written, (problem = TrackingCampaigns::OfferProducts.quote_problem(@brief, answers)) && item(:offer_quote, *problem)].compact
    end
  end

  # Ofrecer, Reactivar y Avisar: el nombre corto de lo que se ofrece o se avisa.
  def what_written
    communicate = @brief['kind'] == 'communicate'
    return item(:offer, 'ok', communicate ? 'Lo que comunicas está escrito.' : 'La oferta está escrita.') if @brief['offer_what'].present?

    item(:offer, 'error', communicate ? 'Escribe qué comunicas.' : 'Escribe qué ofreces.')
  end

  def invite
    event = @campaign.account.events.find_by(id: @brief['event_id'])
    return item(:offer, 'error', 'Elige el evento al que invitas.') unless event

    problem = dates.event(event)
    problem ? item(:offer, *problem) : item(:offer, 'ok', "Invita a «#{event.name}».")
  end

  # Fechas (TrackingCampaigns::Motor2DateCheck): el evento, la vigencia de la promoción y la ventana.
  def dates = @dates ||= TrackingCampaigns::Motor2DateCheck.new(@campaign)

  def validity = (found = dates.validity) && item(*found)

  def window = item(*dates.window)

  # Invitar: los recordatorios (EventReminders.check); Comunicar: sus repeticiones (CommunicateRepeats.check); Ofrecer y
  # Reactivar con vigencia: el «Último aviso» (LastCall.check).
  def reminders
    return item(:reminders, *TrackingCampaigns::EventReminders.check(@campaign)) if @brief['kind'] == 'invite'
    return (found = TrackingCampaigns::CommunicateRepeats.check(@campaign)) && item(:repeats, *found) if @brief['kind'] == 'communicate'

    last_call = TrackingCampaigns::LastCall.check(@campaign)
    last_call && item(:last_call, *last_call)
  end

  def audience
    return item(:audience, 'ok', 'Cada mañana entran los contratos que ya les toca.') if @brief['kind'] == 'renew'
    return item(:audience, 'warning', 'Continua: entran los que agreguen tus automatizaciones («Agregar a campaña»).') if @campaign.continuous?

    data = @campaign.audience.to_h
    chosen = Array(data['filter_payload']).any? || Array(data['contact_ids']).any?
    chosen ? item(:audience, 'ok', 'La audiencia está elegida.') : item(:audience, 'error', 'Elige a quién se le manda.')
  end

  # Lista fría de correo: solo por correo, con tope diario (los rebotes y las quejas queman el buzón).
  def list_items
    return [] unless @campaign.audience.to_h.dig('source', 'type') == 'list'
    return [item(:list, 'error', 'Una lista subida solo se puede mandar por correo.')] unless @campaign.inbox&.email?

    cap = @campaign.daily_cap.to_i
    [cap.zero? ? item(:daily_cap, 'error', 'Con una lista fría pon un máximo por día (empieza con 50 a 100).') : nil,
     cap > 200 ? item(:daily_cap, 'warning', "#{cap} al día es mucho para una lista fría: sube poco a poco.") : nil,
     warmup_item(cap),
     item(:list_inbox, 'warning', 'Para listas frías usa una bandeja o dominio aparte, no el correo principal de tu empresa.')].compact
  end

  def warmup_item(cap)
    return nil if cap.zero?

    unless @brief['warmup']
      return item(:warmup, 'warning',
                  'Si el dominio es nuevo, prende «Calentar el dominio»: empieza con 50 al día y sube solo.')
    end

    item(:warmup, 'ok', "Calentando el dominio: 50 el primer día, luego 100, 200… hasta #{cap} al día.")
  end

  # Correo: el dominio de la bandeja (SPF, DKIM, DMARC). Con lista fría, sin SPF o con un correo gratis no se lanza.
  def domain_items
    return [] unless @campaign.inbox&.email?

    check = TrackingCampaigns::EmailDomainCheck.call(@campaign.inbox.channel.try(:email))
    return [domain_unknown] if check.nil? || check[:error]

    if check[:free]
      return [item(:domain, list? ? 'error' : 'warning',
                   "«#{check[:domain]}» es un correo gratis: para campañas usa el de tu dominio.")]
    end

    [spf_item(check), dkim_item(check), dmarc_item(check)]
  end

  DOMAIN_UNKNOWN = 'No se pudo verificar el dominio del correo (el DNS no contestó). Puedes lanzar; confirma SPF, DKIM y DMARC.'
  def domain_unknown = item(:domain, 'warning', DOMAIN_UNKNOWN)

  def spf_item(check)
    return item(:spf, 'ok', "#{check[:domain]}: SPF listo.") if check[:spf]
    return item(:spf, 'warning', "No se pudo revisar el SPF de #{check[:domain]}.") if check[:spf].nil?

    item(:spf, list? ? 'error' : 'warning',
         "#{check[:domain]} no tiene SPF: tu correo caerá en spam. Agrégalo en el DNS (te lo da tu proveedor de correo).")
  end

  def dkim_item(check)
    return item(:dkim, 'ok', "#{check[:domain]}: DKIM listo.") if check[:dkim]

    item(:dkim, 'warning', "No encontramos la firma DKIM de #{check[:domain]}: confírmala con tu proveedor de correo.")
  end

  def dmarc_item(check)
    return item(:dmarc, 'ok', "#{check[:domain]}: DMARC listo.") if check[:dmarc]

    item(:dmarc, 'warning', "#{check[:domain]} no tiene DMARC: Gmail y Yahoo lo piden para envíos masivos (un TXT en _dmarc.#{check[:domain]}).")
  end

  def list? = @campaign.audience.to_h.dig('source', 'type') == 'list'

  def channel
    inbox = @campaign.inbox
    return item(:channel, 'error', 'Elige la bandeja de WhatsApp o de correo.') unless inbox
    # WhatsApp de prueba (rake whatsapp:test_inbox): sirve para armar y simular, no envía.
    return item(:channel, 'error', "«#{inbox.name}» es de prueba: no envía. Elige una bandeja real para lanzar.") if sandbox?(inbox)

    item(:channel, 'ok', "Sale por «#{inbox.name}».")
  end

  def touch_items
    return [] unless @campaign.inbox

    @campaign.inbox.whatsapp? ? whatsapp_touches : email_touches
  end

  def whatsapp_touches = TrackingCampaigns::Motor2TouchCheck.new(@campaign, attempts).call

  # WhatsApp de prueba (rake whatsapp:test_inbox): sirve para armar y simular, no envía.
  def sandbox?(inbox) = inbox.whatsapp? && inbox.channel.provider_config.to_h['sandbox'].present?

  def email_touches
    subject = if @campaign.email_subject.present?
                item(:subject, 'ok', 'El asunto está escrito.')
              else
                item(:subject, 'error', 'Escribe el asunto del correo.')
              end
    written = (1..attempts).count { |n| TrackingCampaigns::EmailRepeats.ready?(@campaign, n) }
    body = if written == attempts
             item(:bodies, 'ok', "Los #{attempts} correos están escritos.")
           else
             item(:bodies, 'warning', "#{attempts - written} correo(s) sin texto: los escribe el agente con IA para cada contacto.")
           end
    weight = TrackingCampaigns::EmailFiles.check(@campaign, attempts)
    [subject, body, weight && item(:touch_weight, *weight)].compact
  end

  def relay
    return nil if @brief['kind'] == 'survey'

    merged = answers.merge(TrackingCampaigns::Motor2Brief.relay_answers(@brief))
    person = merged['user_id'].present? || merged['team_id'].present?
    return relay_to_agent(person) unless only_person? || merged['relay'] == 'person'
    return item(:relay, 'ok', "#{relay_when}, lo pasa a la persona o equipo que elegiste.") if person
    return item(:relay, 'warning', 'Si alguien pide hablar con una persona, no hay a quién pasarlo: elige una persona o un equipo.') if only_person?

    item(:relay, 'error', "No hay a quién pasar a los interesados: elige persona o equipo en #{relay_step}.")
  end

  # Solo se pasa al que pide una persona: Invitar, Comunicar y cuando lo hace por su cuenta (compra, paga).
  def only_person? = %w[invite communicate].include?(@brief['kind']) || %w[external done].include?(@brief['offer_goal'])

  def relay_when = only_person? ? 'Si pide hablar con una persona' : 'Si le interesa'

  # Con «lo paso a alguien» se elige en la pestaña propia; si no (cita, compra en línea, ya pagó), en «Cómo platica».
  def relay_step
    return '«Cómo platica»' unless @brief['offer_goal'] == 'relay'

    @brief['kind'] == 'renew' ? '«Cómo se paga»' : '«Cuando le interesa»'
  end

  # Al agente de la bandeja: si la bandeja no tiene agente que atienda, cae a la persona del vendedor.
  def relay_to_agent(person)
    agent = @campaign.inbox && Motor2::InboxRouter.principal(@campaign.account_id, @campaign.inbox_id)
    return item(:relay, 'ok', "Si le interesa, lo pasa a «#{agent.name}», el agente de la bandeja.") if agent
    return item(:relay, 'warning', 'La bandeja no tiene agente que atienda: los interesados pasan a la persona o equipo.') if person

    item(:relay, 'error', 'La bandeja no tiene agente que atienda y no hay persona o equipo: los interesados quedarían sin nadie.')
  end

  def attempts = (@touches['attempts'].presence || 1).to_i
end
