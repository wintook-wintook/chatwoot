# Dali Soporte por canales · C2: un turno a la vez por conversación. Si Dali sigue pensando la anterior, este espera; así dos
# mensajes no reciben dos respuestas a lo mismo.
class DaliChannels::ReplyJob < ApplicationJob
  queue_as :default

  LOCK = 3.minutes
  RETRY = 5.seconds

  # false si ya hay alguien contestando ahí. Lo usa también Support::Investigator::Delivery.
  def self.in_turn(conversation_id)
    key = "dali_channels:turn:#{conversation_id}"
    locks = Redis::LockManager.new
    return false unless locks.lock(key, LOCK)

    begin
      yield
      true
    ensure
      locks.unlock(key)
    end
  end

  def perform(message_id)
    message = Message.find_by(id: message_id)
    return if message.nil?

    done = self.class.in_turn(message.conversation_id) { DaliChannels::Turn.new(message).call }
    self.class.set(wait: RETRY).perform_later(message_id) unless done
  end
end
