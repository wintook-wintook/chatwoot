# frozen_string_literal: true

# Plan-Encuestas — manda un texto al cliente: por su conversación (WhatsApp solo con la ventana de 24 h abierta,
# CustomerNotice) o, si no se puede, por correo si tiene. → :sent | :email | :pending (no salió: se manda a mano)
class Surveys::Delivery
  attr_reader :conversation

  def initialize(account, contact, conversation: nil)
    @account = account
    @contact = contact
    @conversation = conversation
  end

  def deliver(text, subject:)
    return :pending unless @contact

    notice = CustomerNotice.new(@account, @contact, conversation: @conversation)
    result = notice.deliver(text)
    @conversation = notice.used_conversation
    return :sent if result == :sent

    email(text, subject) ? :email : :pending
  end

  private

  def email(text, subject)
    return false if @contact.email.blank?

    SurveyMailer.notice(to: @contact.email, subject: subject, body: text, from_name: @account.name).deliver_later
    true
  rescue StandardError => e
    Rails.logger.warn("[Surveys::Delivery] correo a #{@contact.id}: #{e.message}")
    false
  end
end
