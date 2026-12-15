# frozen_string_literal: true

# Campaña por correo — el preencabezado: el texto gris que se ve junto al asunto en la bandeja de entrada, antes de abrir el
# correo (brief['preheader']). Va oculto al principio del correo, con las mismas variables que el asunto. Sin él, el
# programa de correo enseña ahí lo primero que encuentra en el texto. Va en todos los correos de la campaña, como el asunto.
module TrackingCampaigns::EmailPreheader
  MAX_LENGTH = 150
  # Espacios que no se ven: si el preencabezado es corto, evita que se le pegue el principio del correo.
  FILLER = '&#847;&zwnj;&nbsp;' * 80
  STYLE = 'display:none;max-height:0;max-width:0;overflow:hidden;opacity:0;font-size:1px;line-height:1px;color:#ffffff;mso-hide:all;'

  module_function

  def clean(value) = value.to_s.squish.first(MAX_LENGTH).presence

  # El de la campaña de esa conversación, ya con los datos del contacto (nil: no tiene).
  def for(conversation)
    campaign = ContactTracking.where(conversation_id: conversation.id).where.not(tracking_campaign_id: nil).order(:id).last&.tracking_campaign
    text = campaign&.motor2? && campaign.brief.to_h['preheader']
    TrackingCampaigns::EmailSubject.render(text, conversation.contact, campaign) if text.present?
  end

  def html(text)
    return '' if text.blank?

    %(<div style="#{STYLE}">#{ERB::Util.html_escape(text)}#{FILLER}</div>).html_safe # rubocop:disable Rails/OutputSafety
  end
end
