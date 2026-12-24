class EmailReplyWorker
  include Sidekiq::Worker
  sidekiq_options queue: :mailers, retry: 3

  def perform(message_id)
    message = Message.find(message_id)

    return unless message.email_notifiable_message?

    # send the email
    delivered = ConversationReplyMailer.with(account: message.account).email_reply(message).deliver_now
    ChannelTest.email_accepted!(message) if delivered # test del canal (docs/soporte_eficiente_plan.md)
  rescue StandardError => e
    ChatwootExceptionTracker.new(e, account: message.account).capture_exception
    message.update!(status: :failed, external_error: e.message)
  end
end
