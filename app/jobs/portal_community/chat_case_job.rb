# Centro de ayuda · caso al acabarse los intentos del chat (docs/centro_ayuda_casos_plan.md F2, D1).
# La persona no escribió «¿Qué faltó?» a tiempo: se levanta el caso sin el motivo, si todavía toca.
class PortalCommunity::ChatCaseJob < ApplicationJob
  queue_as :low

  def perform(message_id)
    message = PortalChatMessage.find_by(id: message_id)
    return if message.nil?

    PortalCommunity::ChatCase.new(message.portal_chat.portal, message).raise!
  end
end
