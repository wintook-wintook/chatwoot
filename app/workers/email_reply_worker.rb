class EmailReplyWorker
  include Sidekiq::Worker
  sidekiq_options queue: :mailers, retry: 3

  def perform(message_id)
    message = Message.find(message_id)

    return unless message.email_notifiable_message?

    # send the email
    delivered = ConversationReplyMailer.with(account: message.account).email_reply(message).deliver_now
    return no_outgoing_mail(message) unless delivered

    ChannelTest.email_accepted!(message) # test del canal (docs/soporte_eficiente_plan.md)
  rescue StandardError => e
    ChatwootExceptionTracker.new(e, account: message.account).capture_exception
    message.update!(status: :failed, external_error: e.message)
  end

  private

  # C0: ni la bandeja ni el sistema tienen con qué enviar (antes quedaba como enviado).
  def no_outgoing_mail(message)
    reason = I18n.t('errors.inboxes.smtp.none', locale: message.account.locale.presence || I18n.default_locale)
    message.update!(status: :failed, external_error: reason)
  end
end
