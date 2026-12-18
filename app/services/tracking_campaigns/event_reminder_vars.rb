# frozen_string_literal: true

# Campaña con IA · Invitar (2026-12-16) — las variables de la plantilla de los avisos antes del evento que eligió la
# empresa (brief['reminders']['template_vars'], TrackingCampaigns::EventReminderSettings). Las que van con «La IA» o sin
# regla no salen aquí: Motor2::LateMessage se las pide a la IA con el texto del aviso, como antes.
#
#   EventReminderVars.values(config, 'aviso_evento', tracking, link: -> { 'https://…' }) → { '1' => 'Ana', '3' => 'https://…' }
module TrackingCampaigns::EventReminderVars
  module_function

  def values(config, template, tracking, link:)
    TrackingCampaigns::NoticeVars.values(config, template, tracking, { 'event_link' => link })
  end
end
