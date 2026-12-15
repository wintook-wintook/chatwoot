# frozen_string_literal: true

# Campaña con Vendedor IA — «Enviarme una prueba»: el correo del toque, a quien lo está armando, para verlo en su
# bandeja antes de lanzar. Va con el remitente del sistema (no por la bandeja de la campaña): no abre conversación.
# files: { ids: los signed_id de lo que llevaría ese correo, visible: las imágenes a la vista abajo del texto }, para ver la
# prueba igual que le llegará al contacto.
class Motor2CampaignMailer < ActionMailer::Base # rubocop:disable Rails/ApplicationMailer
  default from: ENV.fetch('MAILER_SENDER_EMAIL', 'Kontrolya <accounts@chatwoot.com>')
  include ConversationReplyMailerAttachments

  def test_touch(to:, subject:, body:, signature: nil, files: {})
    html = ChatwootMarkdownRenderer.new([body, signature.presence].compact.join("\n\n")).render_message
    # Igual que el toque real (ConversationReplyMailer#email_reply): el bloque «Botón» llega como botón.
    html = inline_body_images(TrackingCampaigns::EmailButtons.render(html))
    html += attach_files(files[:ids], files.fetch(:visible, true))
    mail(to: to, subject: "[Prueba] #{subject.presence || 'Correo de tu campaña'}") do |format|
      format.html { render html: html.to_s.html_safe } # rubocop:disable Rails/OutputSafety
    end
  end

  private

  # inline: las imágenes a la vista abajo del texto, como en las campañas que todavía no separan insertar de adjuntar.
  def attach_files(ids, inline)
    Array(ids).filter_map do |id|
      blob = ActiveStorage::Blob.find_signed(id)
      next if blob.nil? || blob.byte_size > attachment_budget

      file = attach_blob(blob, visible: inline)
      "<p><img src=\"#{file[:inline]}\" width=\"#{file[:width]}\" style=\"max-width: 100%; height: auto;\"></p>" if file[:inline]
    rescue StandardError => e
      Rails.logger.warn "[Motor2CampaignMailer] adjunto de la prueba no se pudo poner: #{e.message}"
      nil
    end.join.html_safe # rubocop:disable Rails/OutputSafety
  end
end
