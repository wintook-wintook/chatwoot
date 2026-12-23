# Resume lo viejo de una plática larga del chat de Dali (PortalCommunity::ChatSummary), sin hacer esperar a la persona.
class PortalCommunity::ChatSummaryJob < ApplicationJob
  queue_as :low

  def perform(chat_id)
    chat = PortalChat.find_by(id: chat_id)
    PortalCommunity::ChatSummary.new(chat).refresh! if chat
  end
end
