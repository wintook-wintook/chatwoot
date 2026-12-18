# frozen_string_literal: true

# Campaña con IA por WhatsApp — las variables de la plantilla de un aviso, como las eligió la empresa en «Mensajes»
# (TemplateVarRows.vue): «Antes del evento» (TrackingCampaigns::EventReminderVars), «Último aviso» (LastCall) y «Antes de su
# cita» (AppointmentReminder). Las que van con «La IA», sin regla o sin dato no salen aquí: Motor2::LateMessage se las pide a
# la IA con el texto del aviso.
#
#   config['template_vars'] = { 'mi_plantilla' => { '1' => { 'source' => 'contact_first_name', 'text' => '' } } }
#   own: los datos propios de ese aviso { 'appointment_date' => -> { 'viernes 18…' } }
#   NoticeVars.values(config, 'mi_plantilla', tracking, own) → { '1' => 'Ana', '2' => 'viernes 18…' }
module TrackingCampaigns::NoticeVars
  COMMON = %w[ai contact_first_name contact_name contact_company text].freeze

  module_function

  # sources: lo que se puede poner en ese aviso, además de lo de siempre.
  def sanitize(raw, sources)
    Motor2::Sanitizer.plain(raw).to_h.first(4).to_h do |name, vars|
      rules = Motor2::Sanitizer.plain(vars).to_h.first(20).to_h
      [name.to_s.first(200), rules.to_h { |var, rule| [var.to_s.first(60), rule(rule, sources)] }]
    end
  end

  def rule(raw, sources)
    raw = Motor2::Sanitizer.plain(raw).to_h
    { 'source' => raw['source'].to_s.presence_in(COMMON + sources) || 'ai', 'text' => raw['text'].to_s.first(200) }
  end

  def values(config, template, tracking, own = {})
    rules = config.to_h.dig('template_vars', template.to_s).to_h
    rules.transform_values { |rule| value(rule, tracking, own).to_s.squish }.compact_blank
  end

  def value(rule, tracking, own)
    source = rule['source']
    return if source == 'ai'
    return own[source].call if own.key?(source)
    return rule['text'].to_s if source == 'text'

    TrackingCampaigns::TemplateVars.value(tracking.tracking_campaign, tracking.contact, rule)
  end
end
