# frozen_string_literal: true

# Campaña con Vendedor IA — «Enviar prueba a:»: el correo del toque a quien se escriba (por omisión, quien la arma),
# con los adjuntos que llevaría el primer correo de la campaña guardada (ContactTrackings::AttemptFiles.first_touch_ids).
#
#   TrackingCampaigns::TestEmail.new(user, { to:, subject:, body:, signature: }, campaign).call
#   → { sent_to: 'ana@empresa.com' } | { error: '«x» no es un correo válido.' }
class TrackingCampaigns::TestEmail
  def initialize(user, data, campaign = nil)
    @user = user
    @to = data[:to].to_s.strip.presence || user.email
    @subject = data[:subject].to_s
    @body = data[:body].to_s.first(6000)
    @signature = data[:signature]
    @campaign = campaign
  end

  def call
    return { error: "«#{@to.first(80)}» no es un correo válido." } unless @to.match?(URI::MailTo::EMAIL_REGEXP)

    Motor2CampaignMailer.test_touch(to: @to, subject: @subject, body: Motor2::CampaignTouch.fill(@body, Contact.new(name: @user.name)),
                                    signature: @signature, attachment_ids: ContactTrackings::AttemptFiles.first_touch_ids(@campaign))
                        .deliver_later
    { sent_to: @to }
  end
end
