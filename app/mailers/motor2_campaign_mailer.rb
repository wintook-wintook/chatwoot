# frozen_string_literal: true

# Campaña con Vendedor IA — «Enviarme una prueba»: el correo del toque, a quien lo está armando, para verlo en su
# bandeja antes de lanzar. Va con el remitente del sistema (no por la bandeja de la campaña): no abre conversación.
# attachment_ids: signed_id de los blobs que llevaría el primer correo (ContactTrackings::AttemptFiles), para ver el
# flyer en la prueba igual que le llegará al contacto.
class Motor2CampaignMailer < ActionMailer::Base # rubocop:disable Rails/ApplicationMailer
  default from: ENV.fetch('MAILER_SENDER_EMAIL', 'Kontrolya <accounts@chatwoot.com>')
  MAX_ATTACHMENT_BYTES = 10.megabytes

  def test_touch(to:, subject:, body:, signature: nil, attachment_ids: [])
    attach_files(attachment_ids)
    html = ChatwootMarkdownRenderer.new([body, signature.presence].compact.join("\n\n")).render_message
    # Igual que el toque real (ConversationReplyMailer#email_reply): el bloque «Botón» llega como botón.
    html = TrackingCampaigns::EmailButtons.render(html)
    mail(to: to, subject: "[Prueba] #{subject.presence || 'Correo de tu campaña'}") do |format|
      format.html { render html: html.to_s.html_safe } # rubocop:disable Rails/OutputSafety
    end
  end

  private

  def attach_files(ids)
    Array(ids).each do |id|
      blob = ActiveStorage::Blob.find_signed(id)
      next if blob.nil? || blob.byte_size > MAX_ATTACHMENT_BYTES

      attachments[blob.filename.to_s] = { mime_type: blob.content_type, content: blob.download }
    rescue StandardError => e
      Rails.logger.warn "[Motor2CampaignMailer] adjunto de la prueba no se pudo poner: #{e.message}"
    end
  end
end
