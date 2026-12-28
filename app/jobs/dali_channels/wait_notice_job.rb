# Dali Soporte por canales · C3: en el canal no se ve «escribiendo…». Si a los 20 s sigue revisando, lo dice; si ya contestó, nada.
class DaliChannels::WaitNoticeJob < ApplicationJob
  queue_as :default

  AFTER = 20.seconds

  # Mientras Dali piensa (DaliChannels::Turn#answer).
  def self.during(message)
    key = "dali_channels:thinking:#{message.id}"
    Redis::Alfred.set(key, 1, ex: DaliChannels::ReplyJob::LOCK.to_i)
    set(wait: AFTER).perform_later(message.id)
    yield
  ensure
    Redis::Alfred.delete(key)
  end

  def perform(message_id)
    message = Message.find_by(id: message_id)
    return if message.nil? || Redis::Alfred.get("dali_channels:thinking:#{message_id}").nil?

    portal = DaliChannels.portal
    text = PortalCommunity::ChatCase.in_locale(portal) { I18n.t("#{DaliChannels::Turn::SCOPE}.wait") }
    DaliChannels::Outbox.new(message.conversation, portal, message_id).add(text)
  end
end
