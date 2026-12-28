# Dali Soporte por canales · C3: la parte 2, 3… de una respuesta larga (DaliChannels::Outbox).
class DaliChannels::PartJob < ApplicationJob
  queue_as :default

  def perform(conversation_id, text, answered_id)
    conversation = Conversation.find_by(id: conversation_id)
    portal = DaliChannels.portal
    return if conversation.nil? || portal.nil? || !SupportChannelInbox.on?(conversation.inbox_id)

    DaliChannels::Outbox.new(conversation, portal, answered_id).add(text)
  end
end
