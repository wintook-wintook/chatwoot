# Fallas conocidas · K3 (docs/dali_fallas_conocidas_plan.md, D2): entrega UN aviso (SupportFaultNotice).
#   campanita y su chat del Centro de ayuda  siempre (el chat, si está prendido). Juntos: o los dos o ninguno, y se puede reintentar
#   el canal por el que preguntó             solo si sigue siendo suyo y se le puede escribir (WhatsApp, 24 horas)
class Support::FaultDelivery
  def initialize(notice)
    @notice = notice
    @user = notice.user
    @portal = Support::Escalation.portal
  end

  def call
    return unless deliver

    by_channel
  end

  private

  def deliver
    @notice.with_lock do
      next false if @notice.sent_at || !mailbox.member?

      chat = say_in_chat if @portal&.community_enabled?(:chat)
      ring(chat)
      @notice.update!(sent_at: Time.current, portal_chat: chat, via: ['bell', *('chat' if chat)])
    end
  end

  def mailbox
    @mailbox ||= Support::UserMailbox.new(portal: @portal, user: @user, account: @notice.account, session: @notice.support_session)
  end

  def ring(chat) = mailbox.ring(type: 'support_fault_fixed', actor: @notice, text: @notice.content, chat: chat)

  # ---- su chat ----
  def say_in_chat = web_chat.tap { |chat| save(chat) }

  def web_chat
    mailbox.web_chat(title: Support::Escalation.in_portal_locale { I18n.t("#{Support::FaultNotice::SCOPE}.chat_title") })
  end

  def save(chat)
    chat.save_notice!(content: text, choices: Support::Escalation.in_portal_locale { PortalCommunity::FaultReply.choices },
                      support_account_id: @notice.account_id, support_fault_notice: @notice)
  end

  # Con lo que nos contó, para que sepa de qué se le habla.
  def text
    problem = @notice.support_session&.problem
    return @notice.content if problem.blank?

    Support::Escalation.in_portal_locale { I18n.t("#{Support::FaultNotice::SCOPE}.about", problem: problem.truncate(120), text: @notice.content) }
  end

  # ---- el canal por el que preguntó ----
  # Si falla no se reintenta: ya le llegó por los otros dos, y repetir sería avisar dos veces.
  def by_channel
    return unless @portal&.community_enabled?(:chat)

    chat = mailbox.chats.where.not(conversation_id: nil).last
    return unless chat && mailbox.writable?(chat.conversation)

    send_by(chat.conversation, save(chat))
    @notice.update!(via: @notice.via + [chat.channel_name])
  rescue StandardError => e
    Rails.logger.error("[Support::FaultDelivery] aviso #{@notice.id}, canal: #{e.class}")
  end

  def send_by(conversation, saved)
    message = Support::Escalation.in_portal_locale { DaliChannels::ReplyText.new(saved, inbox: conversation.inbox).call }
    DaliChannels::Outbox.new(conversation, @portal, nil).add(message[:text], items: message[:items])
  end
end
