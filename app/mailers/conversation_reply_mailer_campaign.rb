# frozen_string_literal: true

# Lo propio de los correos de una campaña (toques y respuestas de su agente), para ConversationReplyMailer: preencabezado,
# botones, imágenes dentro del texto, firma del catálogo y si sus archivos van solo adjuntos.
module ConversationReplyMailerCampaign
  private

  # La campaña de esta conversación (nil: no es de una).
  def campaign
    return @campaign if defined?(@campaign)

    @campaign = ContactTracking.where(conversation_id: @conversation.id).where.not(tracking_campaign_id: nil).order(:id).last&.tracking_campaign
  end

  # Un toque de campaña donde insertar y adjuntar van aparte (TrackingCampaigns::EmailFiles): sus archivos, solo adjuntos.
  def plain_files? = campaign_touch? && TrackingCampaigns::EmailFiles.on?(campaign)

  # El correo de una campaña: preencabezado, texto con sus botones e imágenes y su firma del catálogo. Las respuestas de su
  # agente llevan la firma sin el banner. nil: un correo normal.
  def campaign_html
    return unless @campaign_touch || ai_agent_message?(@message)

    signature = EmailSignatures::Campaign.for(campaign)
    return unless @campaign_touch || signature

    html = inline_body_images(EmailSignatures::Campaign.place(message_html, signature, banner: @campaign_touch))
    @campaign_touch ? campaign_preheader + html : html
  end

  # El texto, con los botones de un toque de campaña.
  def message_html
    html = ChatwootMarkdownRenderer.new(@message.content.to_s).render_message
    @campaign_touch ? TrackingCampaigns::EmailButtons.render(html) : html
  end

  # El texto que se ve junto al asunto antes de abrirlo (TrackingCampaigns::EmailPreheader).
  def campaign_preheader = TrackingCampaigns::EmailPreheader.html(TrackingCampaigns::EmailPreheader.for(@conversation)).html_safe # rubocop:disable Rails/OutputSafety
end
