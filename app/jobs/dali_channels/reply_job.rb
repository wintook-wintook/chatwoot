# Dali Soporte por canales · C2: un turno a la vez por conversación. Si Dali sigue pensando la anterior, este espera; así dos
# mensajes no reciben dos respuestas a lo mismo.
class DaliChannels::ReplyJob < ApplicationJob
  queue_as :default

  LOCK = 3.minutes
  RETRY = 5.seconds

  def perform(message_id)
    message = Message.find_by(id: message_id)
    return if message.nil?

    key = "dali_channels:turn:#{message.conversation_id}"
    locks = Redis::LockManager.new
    return self.class.set(wait: RETRY).perform_later(message_id) unless locks.lock(key, LOCK)

    begin
      DaliChannels::Turn.new(message).call
    ensure
      locks.unlock(key)
    end
  end
end
