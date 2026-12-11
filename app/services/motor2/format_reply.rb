# frozen_string_literal: true

# Motor 2.0 — el formato de los mensajes de los agentes listos (AgentBase::MessageFormat): el de «Cómo habla tu empresa»
# o el de omisión. Lo usan Motor2::Runner (la respuesta del turno, también en «Probar») y Motor2::Delivery (bienvenida y
# mensajes que arma el código). Los agentes sin función (a medida 2.0) no lo usan.
module Motor2::FormatReply
  module_function

  # turn: { first:, closing: } (AgentBase::MessageFormat.apply); por omisión la firma se queda.
  def call(config, text, conversation: nil, turn: {})
    return text if text.blank? || config.function.nil?

    inbox = conversation&.inbox || config.inbox
    AgentBase::MessageFormat.apply(text, format: AgentBase::MessageFormat.get(config.account), channel: inbox&.channel_type,
                                         signature: config.voice['signature'], turn: turn)
  end
end
