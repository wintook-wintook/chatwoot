# Dali Soporte por canales · C2 (docs/dali_soporte_canales_plan.md §1): lo que Dali hace con un mensaje de una bandeja activa.
#   código para vincular → lo canjea (SupportChannelLink)
#   grupo, o lo lleva una persona del equipo → se calla
#   vinculado → su usuario, su empresa y sus permisos (ChannelAnswer); sin vincular → solo las guías (D17)
# La pregunta y la respuesta quedan en una plática del Centro de ayuda (PortalChat#conversation_id): una por conversación y persona.
class DaliChannels::Turn
  WINDOW = 10.minutes # mensajes seguidos que se contestan juntos
  MAX_PER_HOUR = 20   # por conversación: corta la plática entre dos bots
  STRANGER_PER_DAY = 5
  UNTIL = 'dali_until'.freeze # en la respuesta: hasta qué mensaje contestó
  SCOPE = 'portal_community.chat.channel'.freeze

  def initialize(message)
    @message = message
    @conversation = message.conversation
    @contact_inbox = @conversation.contact_inbox
    @portal = DaliChannels.portal
  end

  def call
    return unless DaliChannels.takes?(@message) # pudieron desactivarla mientras esperaba

    PortalCommunity::ChatCase.in_locale(@portal) { turn }
  rescue StandardError => e
    Rails.logger.error("[DaliChannels] mensaje #{@message.id}: #{e.class} #{e.message}")
  end

  private

  def turn
    code = code_in(@message)
    if code
      redeem(code)
    elsif quiet?
      nil
    elsif question.blank?
      say(I18n.t("#{SCOPE}.write_it"))
    elsif over_limit?
      over_limit
    else
      answer
    end
  end

  def quiet? = SupportChannelLink.group?(@contact_inbox) || newer? || with_person? || too_many_replies?

  def answer
    reply = PortalCommunity::ChatReply.new(portal: @portal, chat: chat, user: user, author_name: author, channel: channel_name).answer(question)
    # Mientras pensaba pudo entrar una persona, o apagarse la bandeja.
    return if (!handed_over?(reply) && with_person?) || !DaliChannels.takes?(@message)

    say(DaliChannels::ReplyText.new(reply, invite: user.nil? && invite?(reply)).to_s)
    hand_over(reply.case_ticket) if handed_over?(reply)
  end

  # ---- quién ----
  def user
    return @user if defined?(@user)

    @user = SupportChannelLink.user_for(@contact_inbox)
  end

  def author = user&.name || @conversation.contact.name

  def channel_name = SupportChannelLink.channel_name(@conversation.inbox)

  def visitor_key = user ? "u#{user.id}" : "c#{@contact_inbox.id}"

  def redeem(code)
    return if too_many_replies?

    result = PortalCommunity::ChannelLinker.new(@contact_inbox).redeem(code)
    name = SupportChannelLink.user_for(@contact_inbox)&.name
    say(I18n.t("#{SCOPE}.linked.#{result}", name: name, agent: @portal.chat_agent_name))
  end

  # ---- la plática ----
  def chat
    @chat ||= (chats.last || chats.create!(account_id: @portal.account_id, user_id: user&.id, author_name: author, author_email: user&.email,
                                           support_account_id: companies&.last_used_id)).tap { |chat| companies&.refresh!(chat) }
  end

  def chats = @portal.portal_chats.where(conversation_id: @conversation.id, visitor_key: visitor_key, hidden_at: nil)

  def companies = user && (@companies ||= PortalCommunity::CompanySwitch.new(portal: @portal, user: user))

  # ---- qué preguntó: lo que mandó seguido y Dali no ha contestado ----
  def question
    @question ||= incoming.where(id: (answered_until + 1)..@message.id)
                          .where('created_at >= ? OR id = ?', [@message.created_at - WINDOW, resolved_at].compact.max, @message.id)
                          .order(:id).reject { |message| code_in(message) }.filter_map { |message| message.content.presence }
                          .join("\n").truncate(@portal.chat_limit(:max_question))
  end

  def newer? = incoming.where('id > ?', @message.id).any? { |message| code_in(message).nil? }

  def answered_until = replies.maximum(Arel.sql("(additional_attributes ->> '#{UNTIL}')::bigint")).to_i

  def code_in(message) = PortalCommunity::ChannelLinker.code_in(message.content)

  def incoming = @conversation.messages.unscope(:order).incoming

  def replies = @conversation.messages.unscope(:order).outgoing.where("additional_attributes ? '#{UNTIL}'")

  # ---- cuándo se calla ----
  # D21: desde que alguien del equipo le escribe, o Dali lo pasó a una persona, hasta que se resuelve la conversación.
  def with_person?
    since = resolved_at || @conversation.created_at
    team = @conversation.messages.unscope(:order).outgoing.where(private: false, sender_type: 'User').where('created_at > ?', since)
                        .where("COALESCE(#{AiFollowUp.message_attr_sql('ai_agent')}, '') <> 'true'")
    team.exists? || handed_over_since?(since)
  end

  def handed_over_since?(since)
    PortalChatMessage.joins(:portal_chat).where(portal_chats: { conversation_id: @conversation.id }, support: true)
                     .where.not(case_ticket_id: nil).exists?(['portal_chat_messages.created_at > ?', since])
  end

  def resolved_at
    return @resolved_at if defined?(@resolved_at)

    @resolved_at = ReportingEvent.where(conversation_id: @conversation.id, name: 'conversation_resolved').maximum(:created_at)
  end

  # ---- topes ----
  def too_many_replies? = replies.where('created_at > ?', 1.hour.ago).count >= MAX_PER_HOUR

  def over_limit?
    limiter = PortalCommunity::Limiter
    return true if user.nil? && limiter.exceeded?("channel_guest:#{@contact_inbox.id}", max: STRANGER_PER_DAY, period: 1.day)

    limiter.chat_exceeded?(@portal, visitor_key)
  end

  # Se avisa una vez al día.
  def over_limit
    return if PortalCommunity::Limiter.exceeded?("channel_told:#{@contact_inbox.id}", max: 1, period: 1.day)

    say(I18n.t("#{SCOPE}.limit"))
  end

  # ---- contestar ----
  # Cómo vincularse: en su primera respuesta y cuando las guías no alcanzaron.
  def invite?(reply) = !reply.answered || chat.questions_count <= 1

  def say(text)
    message = Messages::MessageBuilder.new(Motor2::Delivery.sender(@conversation.account), @conversation,
                                           { content: text, private: false, ai_agent: { name: @portal.chat_agent_name } }).perform
    message.update!(additional_attributes: message.additional_attributes.to_h.merge(UNTIL => @message.id))
  end

  def handed_over?(reply) = reply.support && reply.case_ticket_id.present?

  def hand_over(ticket)
    @conversation.open! unless @conversation.open?
    Messages::MessageBuilder.new(nil, @conversation, { content: I18n.t("#{SCOPE}.note", folio: ticket.folio, name: author), private: true }).perform
  end
end
