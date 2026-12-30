# Dali Soporte por canales · C0 (docs/dali_soporte_canales_plan.md): una pregunta en una plática del Centro de ayuda. La guarda, la
# contesta con quien toca, guarda la respuesta y, si no supo, anota el hueco y agenda el caso. No sabe por dónde llegó la
# pregunta: lo usa el navegador (Public::Api::V1::Portals::ChatsController) y lo usarán los canales.
#   reply = PortalCommunity::ChatReply.new(portal:, chat:, user:, author_name:, zone:, article:)
#   reply.answer('no me llegan los correos') → PortalChatMessage con la respuesta
#   reply.try_again(message)                 → otra respuesta a la misma pregunta, tras un 👎
# channel: 'WhatsApp', 'Telegram'… si llegó por un canal (DaliChannels::Turn). De quien no está vinculado no se anota hueco ni se
# levanta caso: el equipo ya tiene la conversación.
# user: el del sistema (con sus permisos) o nil. En el portal de Dali, con usuario, contesta DaliAnswer; si no, ChatAnswer.
class PortalCommunity::ChatReply
  def initialize(portal:, chat:, user: nil, author_name: nil, zone: nil, article: nil, channel: nil) # rubocop:disable Metrics/ParameterLists
    @portal = portal
    @chat = chat
    @user = user
    @author_name = author_name
    @zone = zone
    @article = article
    @channel = channel
  end

  def answer(question)
    history = @chat.current_history
    asked = @chat.save_question!(question, author_name: @author_name)
    return dali_reply(asked, history) if dali?

    result = PortalCommunity::ChatAnswer.new(portal: @portal).answer(question, history: history, article: @article)
    reply = @chat.save_answer!(content: result.content, article_ids: result.article_ids, answered: result.answered)
    unanswered(reply) unless reply.answered || result.failed # D2: el chat de plano no supo
    reply
  end

  def try_again(message)
    question = message.question_message
    history = @chat.current_history(@chat.messages.where(id: ...question.id).order(:id).to_a)
    result = PortalCommunity::ChatAnswer.new(portal: @portal)
                                        .answer(question.content, history: history, article: @article, rejected: message.attempts_chain)
    reply = @chat.save_answer!(content: with_access_notice(result), article_ids: result.article_ids, answered: result.answered,
                               retry_of: message, attempt: message.attempt + 1, support_account_id: message.support_account_id)
    no_other_answer(message, reply) unless reply.answered || result.failed
    reply
  end

  private

  def dali? = @user.present? && PortalCommunity::DaliAnswer.applies?(@portal, @user)

  # Preguntas sobre mi cuenta · D6 (docs/preguntas_de_mi_cuenta_plan.md F1b): en el portal de Dali, con sesión, un solo
  # modelo decide entre las guías y revisar la cuenta de su empresa (PortalCommunity::DaliAnswer). Si contestó con guías
  # (support false), su 👎 busca otra con ChatAnswer como siempre; si no supo, hueco y caso como siempre.
  def dali_reply(asked, history)
    result = dali.answer(asked.content, history: history)
    # La empresa pudo salir de la pregunta misma (una liga, su nombre o el botón).
    asked.update!(support_account_id: @chat.support_account_id)
    content = [PortalCommunity::SharedPassword.notice(asked.content, result.content), result.content].compact.join("\n\n")
    reply = @chat.save_answer!(content: content, article_ids: result.article_ids.to_a, answered: result.answered,
                               support: result.support, choices: result.choices.to_a, fix_proposals: result.proposals.to_a,
                               case_ticket: result.ticket, channel_test: result.channel_test, support_investigation: result.investigation)
    after_dali(reply, result)
    reply
  end

  def after_dali(reply, result)
    PortalCommunity::ChatSummary.enqueue(@chat)
    PortalCommunity::DeepReview.run(result.investigation) if result.investigation
    unanswered(reply) unless reply.answered || result.failed || reply.support
  end

  def dali
    args = { portal: @portal, chat: @chat, user: @user, zone: @zone, article: @article }
    @channel ? PortalCommunity::ChannelAnswer.new(channel: @channel, **args) : PortalCommunity::DaliAnswer.new(**args)
  end

  def unanswered(reply)
    return if @channel && @user.nil?

    PortalCommunity::DaliGap.unanswered(@portal, reply)
    PortalCommunity::ChatCase.new(@portal, reply).schedule_or_raise!
  end

  # Ya no hay otra respuesta: el 👎 anterior es definitivo y, si el portal lo pide, toca el caso.
  def no_other_answer(message, reply)
    PortalCommunity::DaliGap.no_other(@portal, message)
    PortalCommunity::ChatCase.new(@portal, reply).schedule_or_raise!
  end

  # El aviso por rol («Ojo: …») también en la segunda respuesta, que sale de ChatAnswer (en el portal de Dali, con sesión).
  def with_access_notice(result)
    return result.content unless result.answered && dali?

    articles = @portal.articles.where(id: result.article_ids).index_by(&:id).values_at(*result.article_ids).compact
    [result.content, PortalCommunity::GuideAccess.for_chat(@chat, @user).notice(articles)].compact.join("\n\n")
  end
end
