# frozen_string_literal: true

# Un aviso de texto al cliente por su conversación más reciente (la misma que usan Cotizaciones y el Taller). En
# WhatsApp solo sale con la ventana de 24 h abierta; si no, regresa :pending para que una persona avise a mano (lo
# dice la tarea o la nota de quien lo pidió). Nunca rompe lo que lo llamó.
#   Plan-Organizador-Sectores F1.4 (llegó el pedido) y F1.6 (toca un pago).
#
#   CustomerNotice.new(account, contact, sender: user).deliver(text) → :sent | :pending | :no_conversation
#   conversation: la de preferencia (p. ej. la del caso; F1.5 Calificar al cerrar) si se le puede contestar.
#   #used_conversation: por dónde salió.
class CustomerNotice
  attr_reader :used_conversation

  def initialize(account, contact, sender: nil, conversation: nil)
    @account = account
    @contact = contact
    @sender = sender
    @preferred = conversation
  end

  def deliver(text)
    conversation = preferred_conversation || latest_conversation
    return :no_conversation unless conversation

    @used_conversation = conversation
    return :pending unless Motor2::LateMessage.window_open?(conversation)

    Messages::MessageBuilder.new(sender, conversation, { content: text, message_type: 'outgoing' }).perform
    :sent
  rescue StandardError => e
    Rails.logger.error("[CustomerNotice] contacto #{@contact&.id}: #{e.message}")
    :pending
  end

  private

  def preferred_conversation
    return unless @preferred && @preferred.account_id == @account.id && @preferred.contact_id == @contact&.id

    @preferred if @preferred.can_reply?
  end

  def latest_conversation
    return if @contact.nil?

    @account.conversations.where(contact_id: @contact.id).order(last_activity_at: :desc).limit(10).find(&:can_reply?)
  end

  def sender = @sender || Motor2::Delivery.sender(@account)
end
