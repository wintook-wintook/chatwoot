# Dali Soporte por canales · D21: ¿esta conversación la lleva una persona del equipo? Desde que alguien le escribe, o Dali lo pasó a una persona,
# hasta que se resuelve. Mientras, Dali se calla (DaliChannels::Turn y Support::Investigator::ChannelDelivery).
class DaliChannels::Team
  UNTIL = DaliChannels::Outbox::UNTIL
  HANDED = DaliChannels::Outbox::HANDED

  def initialize(conversation)
    @conversation = conversation
  end

  def attending?
    since = resolved_at || @conversation.created_at
    team = @conversation.messages.unscope(:order).outgoing.where(private: false, sender_type: 'User').where('created_at > ?', since)
                        .where("COALESCE(#{AiFollowUp.message_attr_sql('ai_agent')}, '') <> 'true'")
    team.exists? || replies.where('created_at > ?', since).exists?(["additional_attributes ->> '#{HANDED}' = 'true'"])
  end

  def resolved_at
    return @resolved_at if defined?(@resolved_at)

    @resolved_at = ReportingEvent.where(conversation_id: @conversation.id, name: 'conversation_resolved').maximum(:created_at)
  end

  # Lo que ha contestado Dali, y hasta qué mensaje.
  def replies = @conversation.messages.unscope(:order).outgoing.where("additional_attributes ? '#{UNTIL}'")
  def answered_until = replies.maximum(Arel.sql("(additional_attributes ->> '#{UNTIL}')::bigint")).to_i
end
