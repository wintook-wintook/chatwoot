# frozen_string_literal: true

# Plan-Encuestas — el correo de una encuesta (o el «gracias» del promotor) cuando no se puede por WhatsApp. Va con el
# remitente del sistema y el nombre de la empresa.
class SurveyMailer < ActionMailer::Base # rubocop:disable Rails/ApplicationMailer
  SENDER = ENV.fetch('MAILER_SENDER_EMAIL', 'Kontrolya <accounts@chatwoot.com>')

  def notice(to:, subject:, body:, from_name:)
    address = Mail::Address.new(SENDER[/<(.+)>/, 1] || SENDER)
    address.display_name = from_name.to_s.first(60)
    html = ChatwootMarkdownRenderer.new(body.to_s).render_message
    mail(to: to, subject: subject, from: address.format) do |format|
      format.html { render html: html.to_s.html_safe } # rubocop:disable Rails/OutputSafety
    end
  end
end
