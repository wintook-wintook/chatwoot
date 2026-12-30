# Dali Soporte por canales: escribe en la conversación como Dali Soporte. La marca (UNTIL) dice hasta qué mensaje contestó y va desde que
# se crea el mensaje: con ella se juntan los seguidos y se cuentan los topes.
#   say(texto, items:, handed:)  items: botones; handed: ya lo lleva una persona (DaliChannels::Turn#with_person?)
class DaliChannels::Outbox
  UNTIL = 'dali_until'.freeze
  HANDED = 'dali_handed'.freeze
  GAP = 3.seconds # entre las partes de un mensaje largo, para que lleguen en orden

  def initialize(conversation, portal, answered_id)
    @conversation = conversation
    @portal = portal
    @answered_id = answered_id
  end

  def say(text, items: nil, handed: false)
    first, *rest = DaliChannels::Format.new(@conversation.inbox).split(text)
    write(first, { UNTIL => @answered_id, HANDED => (true if handed) }.compact, items)
    rest.each.with_index(1) { |part, index| DaliChannels::PartJob.set(wait: GAP * index).perform_later(@conversation.id, part, @answered_id) }
  end

  # Sin marca: no es la respuesta (la parte 2 de una, «lo estoy revisando», o el aviso de que una falla ya quedó).
  def add(text, items: nil) = write(text, {}, items)

  def note(text)
    Messages::MessageBuilder.new(nil, @conversation, { content: text, private: true }).perform
  end

  private

  def write(text, marks, items)
    attributes = { ai_agent: true, ai_agent_name: @portal.chat_agent_name, items: items }.compact
    @conversation.messages.create!(account_id: @conversation.account_id, inbox_id: @conversation.inbox_id, message_type: :outgoing,
                                   sender: Motor2::Delivery.sender(@conversation.account), content: text, additional_attributes: marks,
                                   content_type: items ? 'input_select' : 'text', content_attributes: attributes)
  end
end
