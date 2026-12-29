# frozen_string_literal: true

# Motor 2.0 — el cliente escribió en una conversación con agente 2.0. Message lo encola con
# espera (Motor2::WAIT) y aquí se contesta solo el último mensaje: si mandó varios seguidos, o
# si ya se le contestó, no se repite. Si la conversación todavía no tiene agente y la bandeja tiene
# uno que la atiende (Motor2::InboxRouter), aquí empieza su seguimiento.
class Motor2::ReplyJob < ApplicationJob
  queue_as :default

  def perform(message_id)
    message = Message.find_by(id: message_id)
    return unless message&.incoming?

    return unless last_unanswered?(message) && free?(message.conversation_id)

    # Soporte · G0: si algo truena, se sabe en qué conversación y mensaje.
    Support::ErrorContext.with(account_id: message.account_id, conversation_id: message.conversation_id, message_id: message.id) { attend(message) }
  end

  private

  def attend(message)
    tracking = Motor2.tracking_for(message) || start(message)
    return hand_to_v1(message) unless tracking

    Support::ErrorContext.with(tracking_template_id: tracking.tracking_template_id) { Motor2::Reply.new(tracking, message).call }
  end

  # Nadie más tiene la palabra:
  #   - se pausó la campaña (o se terminó con la IA apagada) mientras el mensaje esperaba en la cola: no se contesta;
  #   - un solo dueño: mientras corre un Seguimiento en la conversación, el agente listo no contesta (Motor2::YieldToFollowUp).
  def free?(conversation_id)
    !TrackingCampaign.silences_conversation?(conversation_id) && !AiFollowUp.live_for?(conversation_id)
  end

  # Mientras esperaba, una automatización le dio un agente 1.0 a la conversación: contesta ese.
  def hand_to_v1(message)
    live = ContactTracking.where(conversation_id: message.conversation_id, status: Motor2::LIVE)
    ContactTrackingResponseAnalyzerJob.perform_later(message.id) if live.exists?
  end

  def start(message)
    template = Motor2::InboxRouter.agent_for(message)
    template && Motor2::InboxRouter.start(template, message)
  end

  def last_unanswered?(message)
    messages = message.conversation.messages
    !messages.incoming.exists?(['id > ?', message.id]) &&
      !messages.where(message_type: :outgoing, private: false).where('id > ?', message.id)
               .where("#{AiFollowUp.message_attr_sql('sentiment_auto_reply')} = 'true'").exists?
  end
end
