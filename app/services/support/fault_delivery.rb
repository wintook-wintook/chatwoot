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
      next false if @notice.sent_at || !member?

      chat = say_in_chat if @portal&.community_enabled?(:chat)
      ring(chat)
      @notice.update!(sent_at: Time.current, portal_chat: chat, via: ['bell', *('chat' if chat)])
    end
  end

  # Pudo salir de la empresa entre el clic y la entrega.
  def member? = AccountUser.exists?(user_id: @notice.user_id, account_id: @notice.account_id)

  def ring(chat)
    NotificationBuilder.new(notification_type: 'support_fault_fixed', user: @user, account: @notice.account, primary_actor: @notice,
                            secondary_actor: nil, meta: { 'text' => @notice.content, 'url' => (url(chat) if chat) }.compact).perform
  end

  # La plática va en la dirección (PortalChat.vue).
  def url(chat) = "/hc/#{@portal.slug}/#{@portal.default_locale}#preguntale-#{chat.id}"

  # ---- su chat ----
  def say_in_chat = web_chat.tap { |chat| save(chat) }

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

  def web_chat
    asked_in.where(conversation_id: nil).last || @portal.portal_chats.create!(
      account_id: @portal.account_id, visitor_key: visitor_key, user_id: @user.id, author_name: @user.name, author_email: @user.email,
      support_account_id: @notice.account_id, title: Support::Escalation.in_portal_locale { I18n.t("#{Support::FaultNotice::SCOPE}.chat_title") }
    )
  end

  def visitor_key = "u#{@user.id}"

  # Las suyas donde salió esa revisión, si siguen hablando de esa empresa.
  def asked_in
    session = @notice.support_session_id
    mine = @portal.portal_chats.where(visitor_key: visitor_key, hidden_at: nil, support_account_id: @notice.account_id)
    return mine.none if session.nil?

    mine.where(support_session_id: session)
        .or(mine.where(id: PortalChatMessage.where(support_session_id: session).select(:portal_chat_id))).order(:id)
  end

  # ---- el canal por el que preguntó ----
  # Si falla no se reintenta: ya le llegó por los otros dos, y repetir sería avisar dos veces.
  def by_channel
    return unless @portal&.community_enabled?(:chat)

    chat = asked_in.where.not(conversation_id: nil).last
    return unless chat && writable?(chat.conversation)

    send_by(chat.conversation, save(chat))
    @notice.update!(via: @notice.via + [chat.channel_name])
  rescue StandardError => e
    Rails.logger.error("[Support::FaultDelivery] aviso #{@notice.id}, canal: #{e.class}")
  end

  def send_by(conversation, saved)
    message = Support::Escalation.in_portal_locale { DaliChannels::ReplyText.new(saved, inbox: conversation.inbox).call }
    DaliChannels::Outbox.new(conversation, @portal, nil).add(message[:text], items: message[:items])
  end

  def writable?(conversation)
    inbox = conversation.inbox
    SupportChannelInbox.on?(inbox.id) && DaliChannels.ready?(inbox) && linked?(conversation.contact_inbox) && conversation.can_reply?
  end

  def linked?(contact_inbox)
    contact_inbox && !SupportChannelLink.group?(contact_inbox) &&
      SupportChannelLink.current.exists?(contact_inbox_id: contact_inbox.id, source_id: contact_inbox.source_id, user_id: @user.id)
  end
end
