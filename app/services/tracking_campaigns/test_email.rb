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
    @files = data[:files] # los adjuntos de ESE correo, como están en la pantalla (nil: la campaña es de antes)
    # Generar citas: los botones del correo como están en la pantalla (TrackingCampaigns::EmailChoicesDemo)
    @choices = data[:email_choices].presence && Motor2::Sanitizer.plain(data[:email_choices])
    @type_id = data[:appointment_type_id]
    @account = Current.account || campaign&.account
  end

  def call
    return { error: "«#{@to.first(80)}» no es un correo válido." } unless @to.match?(URI::MailTo::EMAIL_REGEXP)

    Motor2CampaignMailer.test_touch(to: @to, subject: @subject, body: body, signature: @signature,
                                    files: { ids: attachment_ids, visible: @files.nil? }).deliver_later
    { sent_to: @to }
  end

  private

  def body
    text = Motor2::CampaignTouch.fill(@body, Contact.new(name: @user.name), @campaign)
    text = TrackingCampaigns::EmailChoicesDemo.append(@account, text, @choices, @type_id) if @choices.present? && @account
    @campaign ? TrackingCampaigns::EmailFiles.expand(text, @campaign) : text
  end

  def attachment_ids
    return ContactTrackings::AttemptFiles.first_touch_ids(@campaign) if @files.nil? || @campaign.nil?

    TrackingCampaigns::EmailFiles.find(@campaign, @files).map { |file| file.file.blob.signed_id }
  end
end
