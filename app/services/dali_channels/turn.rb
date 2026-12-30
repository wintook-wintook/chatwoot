# Dali Soporte por canales · C2 (docs/dali_soporte_canales_plan.md §1): lo que Dali hace con un mensaje de una bandeja activa.
#   código para vincular → lo canjea (SupportChannelLink)
#   «Ya quedó» o «Sigue igual» a un aviso de falla corregida → lo anota, aunque lo lleve una persona (PortalCommunity::FaultReply)
#   grupo, o lo lleva una persona del equipo → se calla
#   vinculado → su usuario, su empresa y sus permisos (ChannelAnswer); sin vincular → solo las guías (D17)
# La pregunta y la respuesta quedan en una plática del Centro de ayuda (PortalChat#conversation_id): una por conversación y persona.
class DaliChannels::Turn
  WINDOW = 10.minutes # mensajes seguidos que se contestan juntos
  MAX_PER_HOUR = 20   # por conversación: corta la plática entre dos bots
  UNTIL = DaliChannels::Outbox::UNTIL
  HANDED = DaliChannels::Outbox::HANDED
  # De quien no está vinculado lo decide el código (ChatAnswer solo contesta guías). «Agente IA» no es una persona.
  PERSON = /\b(?:hablar|platicar|comunic\w+|contactar|p[aá]s[ae]\w*|atiend\w+)\b.{0,25}
            \b(?:persona|alguien|humano|asesor\w*|ejecutiv\w+|agente(?!s?\s+ia\b))\b/ix
  PERSON_ONLY = /\A(?:una?\s+)?(?:persona|humano|asesora?|agente)[\s.!]*\z/i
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
    return redeem(code) if code
    return say(reply_to(told).content) if answers_notice?

    respond
  end

  def respond
    if quiet?
      nil
    elsif question.blank?
      say(I18n.t("#{SCOPE}.write_it"))
    elsif over_limit?
      over_limit
    elsif user.nil? && asks_for_person?
      hand_over(I18n.t("#{SCOPE}.handed_guest"), I18n.t("#{SCOPE}.note_guest", name: author))
    else
      answer
    end
  end

  def quiet? = SupportChannelLink.group?(@contact_inbox) || newer? || with_person? || too_many_replies?

  def answer
    reply = DaliChannels::WaitNoticeJob.during(@message) { reply_to(question) }
    # Mientras pensaba pudo entrar una persona, o apagarse la bandeja.
    return if with_person? || !DaliChannels.takes?(@message)
    return hand_over_case(reply.case_ticket) if reply.support && reply.case_ticket_id

    message = DaliChannels::ReplyText.new(reply, inbox: @conversation.inbox, invite: (invite(reply) if user.nil?)).call
    say(message[:text], items: message[:items])
  end

  def reply_to(text)
    PortalCommunity::ChatReply.new(portal: @portal, chat: chat, user: user, author_name: author, channel: channel_name).answer(text)
  end

  # Solo este mensaje: el aviso pudo llegar a media plática con el equipo.
  def told = DaliChannels::Choices.resolve(@message.content.to_s, offered)

  def answers_notice?
    return false if SupportChannelLink.group?(@contact_inbox) || user.nil? || chats.last.nil?

    PortalCommunity::FaultReply.new(chat: chats.last, user: user).answers?(chats.last.current_history, told)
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
                          .map { |text| DaliChannels::Choices.resolve(text, offered) }.join("\n").truncate(@portal.chat_limit(:max_question))
  end

  # Los botones de su última respuesta: «2» o el botón del canal es una de esas opciones.
  def offered = @offered ||= chats.last&.messages&.reload&.last&.choices.to_a

  def asks_for_person? = question.match?(PERSON) || question.match?(PERSON_ONLY)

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
    team.exists? || replies.where('created_at > ?', since).exists?(["additional_attributes ->> '#{HANDED}' = 'true'"])
  end

  def resolved_at
    return @resolved_at if defined?(@resolved_at)

    @resolved_at = ReportingEvent.where(conversation_id: @conversation.id, name: 'conversation_resolved').maximum(:created_at)
  end

  # ---- topes ----
  def too_many_replies? = replies.where('created_at > ?', 1.hour.ago).count >= MAX_PER_HOUR

  def over_limit?
    limiter = PortalCommunity::Limiter
    return true if user.nil? && limiter.exceeded?("channel_guest:#{@contact_inbox.id}", max: @portal.chat_limit(:questions_per_guest), period: 1.day)

    limiter.chat_exceeded?(@portal, visitor_key)
  end

  # Se avisa una vez al día. A quien no está vinculado, que vinculándose puede seguir.
  def over_limit
    return if PortalCommunity::Limiter.exceeded?("channel_told:#{@contact_inbox.id}", max: 1, period: 1.day)

    say(user ? I18n.t("#{SCOPE}.limit") : I18n.t("#{SCOPE}.limit_guest", url: DaliChannels::ReplyText.link_url(@portal)))
  end

  # ---- contestar ----
  # Cómo vincularse: siempre que pregunte por su cuenta o le falle algo; si no, en su primera respuesta y cuando las guías no alcanzaron.
  def invite(reply)
    return :invite_check if Support::AccountText.match?(question)

    :invite if !reply.answered || chat.questions_count <= 1
  end

  def say(text, **) = outbox.say(text, **)

  def outbox = @outbox ||= DaliChannels::Outbox.new(@conversation, @portal, @message.id)

  # Desde aquí contesta el equipo, en esta misma conversación.
  def hand_over(text, note)
    say(text, handed: true)
    outbox.note(note)
    @conversation.open! unless @conversation.open?
  end

  def hand_over_case(ticket)
    hand_over(I18n.t("#{SCOPE}.handed", email: user.email), I18n.t("#{SCOPE}.note", folio: ticket.folio, name: author))
  end
end
