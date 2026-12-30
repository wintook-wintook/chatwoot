# Agente de soporte: por dónde le llega algo de Dali a una persona sin que lo esté preguntando en ese momento. Lo usan el aviso de falla corregida
# (Support::FaultDelivery) y la investigación a fondo (Support::Investigator::Delivery).
#   chats          sus pláticas donde salió esa revisión, si siguen hablando de esa empresa
#   web_chat       la del Centro de ayuda; si no tiene, una nueva con ese título
#   ring(…)        la campanita, que abre esa plática
#   writable?(c)   ¿se le puede escribir por esa conversación? Bandeja activa, sigue siendo suya y dentro de la ventana del canal (WhatsApp, 24 h)
class Support::UserMailbox
  def initialize(portal:, user:, account:, session:)
    @portal = portal
    @user = user
    @account = account
    @session = session
  end

  # Pudo salir de la empresa mientras tanto.
  def member? = @user.present? && AccountUser.exists?(user_id: @user.id, account_id: @account.id)

  def chats
    mine = @portal.portal_chats.where(visitor_key: visitor_key, hidden_at: nil, support_account_id: @account.id)
    return mine.none if @session.nil?

    mine.where(support_session_id: @session.id)
        .or(mine.where(id: PortalChatMessage.where(support_session_id: @session.id).select(:portal_chat_id))).order(:id)
  end

  def web_chat(title:)
    chats.where(conversation_id: nil).last || @portal.portal_chats.create!(
      account_id: @portal.account_id, visitor_key: visitor_key, user_id: @user.id, author_name: @user.name, author_email: @user.email,
      support_account_id: @account.id, title: title
    )
  end

  def ring(type:, actor:, text:, chat: nil)
    NotificationBuilder.new(notification_type: type, user: @user, account: @account, primary_actor: actor, secondary_actor: nil,
                            meta: { 'text' => text, 'url' => (url(chat) if chat) }.compact).perform
  end

  def writable?(conversation)
    inbox = conversation.inbox
    SupportChannelInbox.on?(inbox.id) && DaliChannels.ready?(inbox) && linked?(conversation.contact_inbox) && conversation.can_reply?
  end

  private

  def visitor_key = "u#{@user.id}"

  # La plática va en la dirección (PortalChat.vue).
  def url(chat) = "/hc/#{@portal.slug}/#{@portal.default_locale}#preguntale-#{chat.id}"

  def linked?(contact_inbox)
    contact_inbox && !SupportChannelLink.group?(contact_inbox) &&
      SupportChannelLink.current.exists?(contact_inbox_id: contact_inbox.id, source_id: contact_inbox.source_id, user_id: @user.id)
  end
end
