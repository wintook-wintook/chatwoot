# frozen_string_literal: true

# Motor 2.0 — manda la respuesta del agente a la conversación, con la misma identidad que el
# 1.0 (ContactTrackings::AgentIdentity) y la traza del turno para el probador y el 👍/👎.
# En correo lleva la firma del agente y el pie de baja (ContactTrackings::Signature).
module Motor2::Delivery
  module_function

  def send_reply(tracking, conversation, text, trace: nil, attachments: [], exact: false) # rubocop:disable Metrics/ParameterLists
    return if text.blank? && attachments.empty?

    text = formatted(tracking, conversation, text.to_s) unless exact # la despedida o el contacto de la empresa, tal cual
    params = { content: ContactTrackings::Signature.apply(text.to_s, tracking), private: false,
               ai_agent: ContactTrackings::AgentIdentity.for(tracking.tracking_template) }
    params[:attachments] = attachments if attachments.any?
    message = Messages::MessageBuilder.new(sender(tracking.account), conversation, params).perform
    message.content_attributes[:sentiment_auto_reply] = true
    message.content_attributes[:motor2_tracking_id] = tracking.id
    message.content_attributes[:motor2] = trace if trace
    message.save!
    message
  end

  # El formato de los mensajes (Motor2::FormatReply): bienvenida, recordatorios y mensajes que arma el código. Si
  # falla, el texto tal cual.
  def formatted(tracking, conversation, text)
    Motor2::FormatReply.call(Motor2::Config.for(tracking), text, conversation: conversation)
  rescue StandardError => e
    Support::InternalErrors.record(e, source: 'agent_2', level: 'warning')
    Rails.logger.warn("[Motor2] formato: #{e.message}")
    text
  end

  def note(tracking, conversation, text)
    Messages::MessageBuilder.new(sender(tracking.account), conversation,
                                 { message_type: 'outgoing', content: text, private: true }).perform
  rescue StandardError => e
    Support::InternalErrors.record(e, source: 'agent_2')
    Rails.logger.error("[Motor2] nota privada: #{e.message}")
  end

  # El mismo «usuario» con el que escribe el 1.0.
  def sender(account)
    account.users.first || AccountUser.where(account_id: account.id).first&.user || User.first
  end
end
