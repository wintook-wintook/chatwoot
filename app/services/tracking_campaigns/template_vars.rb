# frozen_string_literal: true

# Campaña con Vendedor IA por WhatsApp — de dónde sale cada variable de la plantilla de cada toque:
#
#   touches['template_vars'] = { 'promo_noviembre' => { '1' => { 'source' => 'contact_first_name' },
#                                                       '2' => { 'source' => 'offer_what' },
#                                                       'fecha' => { 'source' => 'text', 'text' => '30 de noviembre' } } }
#
# Lo usa Motor2::CampaignTemplateVarsHook (Whatsapp::TemplateParamsProcessor) al mandar el toque, y «Simular». Si trae
# variables en el encabezado (o no hay con qué llenarla), se llena como siempre.
module TrackingCampaigns::TemplateVars
  SOURCES = %w[contact_first_name contact_name contact_company offer_what offer_until event_name event_date event_place
               last_purchase due_what due_date due_amount text].freeze
  VAR = /\{\{\s*([\w.]+)\s*\}\}/

  module_function

  def sanitize(raw)
    Motor2::Sanitizer.plain(raw).to_h.first(20).to_h do |name, vars|
      rules = Motor2::Sanitizer.plain(vars).to_h.first(20).to_h
      [name.to_s.first(200), rules.transform_keys { |var| var.to_s.first(60) }.transform_values { |r| rule(r) }]
    end
  end

  def rule(raw)
    raw = Motor2::Sanitizer.plain(raw)
    { 'source' => raw['source'].to_s.presence_in(SOURCES) || 'text', 'text' => raw['text'].to_s.first(200) }
  end

  def mapping(campaign, template_name) = campaign&.touches.to_h.dig('template_vars', template_name.to_s).to_h

  # Los parámetros para Meta (como TemplateParamsProcessor#success_result), o nil para llenarla como siempre.
  def parameters(campaign, contact, template)
    return nil if header_variables?(template)

    rules = mapping(campaign, template.to_h['name'])
    vars = variables(template)
    values = vars.each_with_index.to_h { |var, i| [var, filled(campaign, contact, rules[var] || guess(campaign, i))] }
    return nil if vars.empty? || values.values.any?(&:blank?)

    { success: true, errors: [], parameters: build(vars, values) }
  end

  # Sin regla: {{1}} es el nombre y las demás, lo de ese tipo (como campaignFlow.js › KIND_SOURCES).
  KIND_SOURCES = { 'invite' => %w[event_name event_date event_place], 'renew' => %w[due_what due_date due_amount],
                   'reactivate' => %w[offer_what last_purchase offer_until], 'offer' => %w[offer_what offer_until last_purchase],
                   'appointments' => %w[offer_what offer_until] }.freeze

  def guess(campaign, index)
    return { 'source' => 'contact_first_name' } if index.zero?

    { 'source' => KIND_SOURCES.fetch(campaign.brief.to_h['kind'], [])[index - 1] || 'offer_what' }
  end

  # El nombre corto de lo que ofrece o comunica, o la vigencia: «30 de noviembre».
  def offer_value(campaign, source)
    return campaign.brief.to_h['offer_what'].to_s.squish.first(200) if source == 'offer_what'

    date = TrackingCampaigns::OfferProducts.valid_until(campaign.brief.to_h['valid_until'])&.to_date
    date && "#{date.day} de #{TrackingCampaigns::ContactFacts::MONTHS[date.month - 1]}"
  end

  # Un dato que falta nunca se llena con texto interno: antes la llenaba el relleno de siempre y al cliente le salía el
  # objetivo del agente («…sobre Despertar el interés con la oferta de la campaña», 2026-12-14).
  def filled(campaign, contact, rule)
    value(campaign, contact, rule) || BLANKS[rule['source']] || campaign.brief.to_h['offer_what'].to_s.squish.first(200).presence
  end

  BLANKS = { 'contact_first_name' => 'cliente', 'contact_name' => 'cliente', 'contact_company' => 'tu empresa' }.freeze

  # ¿Esa variable se queda sin dato? Sin regla o con un texto fijo sin escribir.
  def missing?(rule) = rule.blank? || (rule['source'] == 'text' && rule['text'].to_s.strip.blank?)

  def variables(template)
    body = Array(template.to_h['components']).find { |c| c['type'] == 'BODY' }&.dig('text').to_s
    body.scan(VAR).flatten.uniq
  end

  def build(vars, values)
    return vars.sort_by(&:to_i).map { |var| { type: 'text', text: values[var].to_s } } if vars.all? { |v| v.match?(/\A\d+\z/) }

    builder = Whatsapp::PopulateTemplateParametersService.new
    vars.map { |var| builder.build_named_parameter(var, values[var]) }
  end

  def header_variables?(template)
    header = Array(template.to_h['components']).find { |c| c['type'] == 'HEADER' }
    header.present? && header['text'].to_s.match?(VAR)
  end

  def value(campaign, contact, rule)
    rule = rule.to_h
    case rule['source']
    when 'contact_first_name' then contact&.name.to_s.strip.split(/\s+/).first
    when 'contact_name' then contact&.name.to_s.strip
    when 'contact_company' then company(contact)
    when 'offer_what', 'offer_until' then offer_value(campaign, rule['source'])
    when 'event_name', 'event_date', 'event_place' then event_value(campaign, rule['source'])
    else other_value(contact, rule)
    end.presence
  end

  # Los datos de cada contacto (TrackingCampaigns::ContactFacts) o el texto fijo.
  def other_value(contact, rule)
    return rule['text'].to_s unless TrackingCampaigns::ContactFacts::KEYS.include?(rule['source'])

    contact ? TrackingCampaigns::ContactFacts.new(contact).values[rule['source']] : nil
  end

  # La organización del contacto (el campo «Empresa» del contacto ya no se usa).
  def company(contact)
    contact&.organization&.name.to_s.strip
  end

  def event_value(campaign, source)
    event = campaign.event || campaign.account.events.find_by(id: campaign.brief.to_h['event_id'])
    return nil unless event
    return event.name if source == 'event_name'
    return event.location if source == 'event_place'

    Motor2::Skills::Appointments.label(event.starts_at.in_time_zone(TrackingCampaigns::Zone.name(campaign.inbox)))
  end
end
