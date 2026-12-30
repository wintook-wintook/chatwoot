# Dali investiga en la plática · I5 (docs/dali_investiga_en_la_platica_plan.md): la respuesta de lo que se preguntó por WhatsApp, Telegram…
#   se le puede escribir              por ahí mismo; si pasa a una persona, el equipo sigue en esa conversación
#   pasaron las 24 horas, se          campanita y su chat del Centro de ayuda
#   desvinculó o apagaron la bandeja
#   ya lo lleva una persona           Dali no se mete: lo que encontró va como nota interna
#   ya no es de esa empresa           nada
# Lo llama Support::Investigator::Delivery, con la investigación bloqueada. web_only: el canal tronó.
class Support::Investigator::ChannelDelivery
  SCOPE = 'support.investigator.reply'.freeze

  def initialize(investigation, asked, web_only: false)
    @investigation = investigation
    @session = investigation.support_session
    @chat = asked.portal_chat
    @conversation = @chat.conversation
    @portal = @chat.portal
    @web_only = web_only
    @team = DaliChannels::Team.new(@conversation)
    @mailbox = Support::UserMailbox.new(portal: @portal, user: @session.user, account: investigation.account, session: @session)
  end

  # false: todavía no toca (una persona ya lo atiende y aún no hay resultado que dejarle). about: lo de «Sobre lo que preguntaste antes».
  def call(late:, about:)
    return quiet(late) if !@mailbox.member? || @team.attending?
    return by_web(late) if @web_only || !@mailbox.writable?(@conversation)

    by_channel(late, about)
  end

  private

  def reply(late, place) = Support::Investigator::Reply.new(@investigation).call(late: late, place: place)

  # Si es falla nuestra, su caso se levanta igual; lo demás no abre otro caso.
  def quiet(late)
    return false if late

    reply(late, :quiet)
    note = @investigation.reload.result.to_h['nota']
    outbox.note(t(:team_note, problem: problem, text: note)) if note.present? && @investigation.case_ticket.nil? && @team.attending?
    true
  end

  def by_channel(late, about)
    answer = reply(late, :channel)
    return true if answer.content.blank?

    saved = save(@chat, answer, [about, answer.content])
    message = Support::Escalation.in_portal_locale { DaliChannels::ReplyText.new(saved, inbox: @conversation.inbox).call }
    outbox.say(message[:text], items: message[:items], handed: saved.case_ticket_id.present?)
    hand_over(saved.case_ticket) if saved.case_ticket
    true
  end

  # Desde aquí contesta el equipo, en esta misma conversación (DaliChannels::Turn#hand_over).
  def hand_over(ticket)
    outbox.note(Support::Escalation.in_portal_locale do
      I18n.t("#{DaliChannels::Turn::SCOPE}.note_deep", folio: ticket.folio, name: @session.user.name)
    end)
    @conversation.open! unless @conversation.open?
  end

  def by_web(late)
    answer = reply(late, :web)
    return true if answer.content.blank?

    chat = @mailbox.web_chat(title: problem)
    save(chat, answer, [t(:about, problem: problem), answer.content])
    @mailbox.ring(type: 'support_answer_ready', actor: @investigation, text: answer.content.squish.truncate(200), chat: chat)
    true
  end

  # Lo que conteste es de este problema.
  def save(chat, answer, parts)
    chat.update!(support_session: @session) if chat.support_account_id == @investigation.account_id
    chat.save_notice!(content: parts.compact.join("\n\n"), choices: answer.choices.to_a, support_account_id: @investigation.account_id,
                      support_session: @session, support_investigation: @investigation, case_ticket: (answer.ticket if answer.kind == 'person'))
  end

  def problem = @session.problem.squish.truncate(120)
  def outbox = @outbox ||= DaliChannels::Outbox.new(@conversation, @portal, @team.answered_until)
  def t(key, **) = Support::Escalation.in_portal_locale { I18n.t("#{SCOPE}.#{key}", **) }
end
