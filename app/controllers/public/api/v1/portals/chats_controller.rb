# Centro de ayuda · Comunidad (F5). Chat con IA del portal: contesta con los artículos del portal y cada respuesta
# se califica 👍/👎 (con motivo opcional en 👎). Quién puede usarlo (D1): en el portal de Dali, con la sesión del panel;
# en los de clientes, con el correo confirmado por código. Una plática por visitante y día, o desde «Nueva conversación».
# Con 👎 el chat vuelve a buscar otra respuesta las veces que diga el portal (community.chat_retries) antes de pedir
# «¿Qué faltó?»: rate contesta retry: true y el portal llama a try_again.
# Ya sin intentos, si el portal lo pide se levanta un caso en Tickets (docs/centro_ayuda_casos_plan.md): al momento si
# trae el motivo, o a los 10 min sin él. rate contesta case: { mode, folio } cuando lo levantó.
class Public::Api::V1::Portals::ChatsController < Public::Api::V1::Portals::BaseController
  # Los topes (preguntas por persona y por portal al día, largo de la pregunta) se configuran por portal:
  # community['limits'] (PortalCommunity::LIMITS).
  SHOWN_MESSAGES = 200

  before_action :portal
  around_action :use_portal_locale
  before_action :ensure_chat_enabled
  before_action :set_visitor
  before_action :ensure_own_chat

  def show
    chat = open_chat
    render json: { chat_id: chat&.id, viewer: viewer_json, handoff: handoff?, chat_case: @portal.chat_case_enabled?, max_question: max_question,
                   company: company_json(chat), agent_name: @portal.chat_agent_name,
                   messages: chat ? messages_json(chat.messages.last(SHOWN_MESSAGES)) : [] }
  end

  def create
    question = params[:question].to_s.strip
    return render(json: { error: 'identify', viewer: viewer_json }, status: :unauthorized) if @visitor.nil?
    return render(json: { error: 'question' }, status: :unprocessable_entity) unless question.length.between?(2, max_question)
    return render(json: { error: 'too_many' }, status: :too_many_requests) if over_limit?

    chat = open_chat || new_chat
    reply = answer_and_save(chat, question)
    render json: { chat_id: chat.id, message: messages_json([reply]).first, handoff: handoff?, company: company_json(chat) }
  end

  def rate
    message = visitor_answer
    return head(:not_found) if message.nil?

    before = message.rating
    message.rate!(params[:value].to_s, params[:reason])
    return render(json: { id: message.id, rating: message.rating, retry: false }) if message.support # F9: el caso es F10

    retry_next = before != 'down' && message.retryable?(max_retries)
    PortalCommunity::DaliGap.rating_changed(@portal, message, final: !retry_next)
    ticket = chat_case_after_rating(message)
    render json: { id: message.id, rating: message.rating, retry: retry_next, case: case_json(ticket) }
  rescue ActiveRecord::RecordInvalid
    render json: { error: 'value' }, status: :unprocessable_entity
  end

  # Otra respuesta a la misma pregunta, sin los artículos de las que recibieron 👎.
  def try_again
    message = visitor_answer
    return head(:not_found) if message.nil?
    return render(json: { error: 'retry' }, status: :unprocessable_entity) unless message.retryable?(max_retries)
    return render(json: { error: 'too_many' }, status: :too_many_requests) if over_limit?

    reply = retry_and_save(message)
    render json: { message: messages_json([reply]).first, handoff: handoff? }
  end

  # «Nueva conversación»: lo siguiente que pregunte empieza una plática aparte (la anterior queda guardada).
  def restart
    return render(json: { error: 'identify', viewer: viewer_json }, status: :unauthorized) if @visitor.nil?

    chat = open_chat && (history.unused(open_chat.support_account_id) || new_chat(open_chat.support_account_id))
    render json: { chat_id: chat&.id, company: company_json(chat), messages: [] }
  end

  private

  # Estas rutas no traen idioma: las respuestas fijas («no lo encontré») van en el idioma principal del portal.
  def use_portal_locale(&)
    wanted = portal.default_locale.to_s
    locale = [wanted, wanted.split('_').first].find { |code| I18n.available_locales.map(&:to_s).include?(code) }
    I18n.with_locale(locale || I18n.default_locale, &)
  end

  def ensure_chat_enabled
    head :not_found unless portal.community_enabled?(:chat)
  end

  def set_visitor
    @visitor = PortalCommunity::Visitor.from_request(@portal, cookies)
  end

  def visitor_key = @visitor&.key

  # La que pide el navegador (chat_id) o la de las últimas 24 h (docs/soporte_eficiente_plan.md E2).
  def open_chat
    return if @visitor.nil?

    @open_chat ||= (params[:chat_id].present? ? history.find(params[:chat_id]) : history.current)
                   &.tap { |chat| company_switch&.refresh!(chat) }
  end

  # La plática de otra persona, o una que ya no existe, es lo mismo: no está.
  def ensure_own_chat
    head(:not_found) if @visitor && params[:chat_id].present? && open_chat.nil?
  end

  def history
    @history ||= PortalCommunity::ChatHistory.new(portal: @portal, visitor_key: visitor_key, company_ids: company_ids.to_a)
  end

  # Sus empresas de hoy; nil en portales de clientes.
  def company_ids = company_switch&.members&.map(&:account_id)

  def new_chat(company_id = nil)
    @portal.portal_chats.create!(visitor_key: visitor_key, user_id: @visitor.user_id, author_name: @visitor.name,
                                 author_email: @visitor.email, support_account_id: company_id || company_switch&.last_used_id)
  end

  # De qué empresa se habla (docs/soporte_eficiente_plan.md F1): solo en el portal de Dali y con la sesión del panel.
  def company_switch
    return unless support_user && PortalCommunity::DaliAnswer.applies?(@portal, support_user)

    @company_switch ||= PortalCommunity::CompanySwitch.new(portal: @portal, user: support_user)
  end

  def company_json(chat) = company_switch&.options(chat)

  def answer_and_save(chat, question)
    history = chat.current_history
    asked = chat.save_question!(question, author_name: @visitor.name)
    return dali_reply(chat, asked, history) if support_user && PortalCommunity::DaliAnswer.applies?(@portal, support_user)

    result = PortalCommunity::ChatAnswer.new(portal: @portal).answer(question, history: history, article: open_article)
    reply = chat.save_answer!(content: result.content, article_ids: result.article_ids, answered: result.answered)
    unless reply.answered || result.failed
      PortalCommunity::DaliGap.unanswered(@portal, reply)
      PortalCommunity::ChatCase.new(@portal, reply).schedule_or_raise! # D2: el chat de plano no supo
    end
    reply
  end

  # Preguntas sobre mi cuenta · D6 (docs/preguntas_de_mi_cuenta_plan.md F1b): en el portal de Dali, con sesión, un solo
  # modelo decide entre las guías y revisar la cuenta de su empresa (PortalCommunity::DaliAnswer). Si contestó con guías
  # (support false), su 👎 busca otra con ChatAnswer como siempre; si no supo, hueco y caso como siempre.
  def dali_reply(chat, asked, history)
    result = PortalCommunity::DaliAnswer.new(portal: @portal, chat: chat, user: support_user, zone: visitor_zone, article: open_article)
                                        .answer(asked.content, history: history)
    # La empresa pudo salir de la pregunta misma (una liga, su nombre o el botón).
    asked.update!(support_account_id: chat.support_account_id)
    reply = chat.save_answer!(content: result.content, article_ids: result.article_ids.to_a, answered: result.answered,
                              support: result.support, choices: result.choices.to_a, fix_proposals: result.proposals.to_a,
                              case_ticket: result.ticket, channel_test: result.channel_test)
    PortalCommunity::ChatSummary.enqueue(chat)
    dali_unanswered(reply) unless reply.answered || result.failed || reply.support
    reply
  end

  def visitor_zone = ActiveSupport::TimeZone[params[:tz].to_s]

  def dali_unanswered(reply)
    PortalCommunity::DaliGap.unanswered(@portal, reply)
    PortalCommunity::ChatCase.new(@portal, reply).schedule_or_raise!
  end

  def support_user = (@support_user ||= User.find_by(id: @visitor.user_id) if @visitor&.user_id)

  def retry_and_save(message)
    chat = message.portal_chat
    chain = message.attempts_chain
    question = message.question_message
    history = chat.current_history(chat.messages.where(id: ...question.id).order(:id).to_a)
    result = PortalCommunity::ChatAnswer.new(portal: @portal)
                                        .answer(question.content, history: history, article: open_article, rejected: chain)
    reply = chat.save_answer!(content: with_access_notice(chat, result), article_ids: result.article_ids, answered: result.answered,
                              retry_of: message, attempt: message.attempt + 1, support_account_id: message.support_account_id)
    no_other_answer(message, reply) unless reply.answered || result.failed
    reply
  end

  # El aviso por rol («Ojo: …») también en la segunda respuesta, que sale de ChatAnswer (en el portal de Dali, con sesión).
  def with_access_notice(chat, result)
    return result.content unless result.answered && support_user && PortalCommunity::DaliAnswer.applies?(@portal, support_user)

    articles = @portal.articles.where(id: result.article_ids).index_by(&:id).values_at(*result.article_ids).compact
    [result.content, PortalCommunity::GuideAccess.for_chat(chat, support_user).notice(articles)].compact.join("\n\n")
  end

  # Ya no hay otra respuesta: el 👎 anterior es definitivo y, si el portal lo pide, toca el caso.
  def no_other_answer(message, reply)
    PortalCommunity::DaliGap.no_other(@portal, message)
    PortalCommunity::ChatCase.new(@portal, reply).schedule_or_raise!
  end

  # 👍 → nota en el caso si ya había (D6). 👎 → el caso, si ya toca (D1).
  def chat_case_after_rating(message)
    if message.rating == 'up'
      PortalCommunity::ChatCase.rated_up(message)
      return
    end

    PortalCommunity::ChatCase.new(@portal, message).schedule_or_raise!
  end

  # D5: en el interno no se enseña el folio; en el del cliente sí.
  def case_json(ticket)
    return if ticket.nil?

    { mode: ticket.internal? ? 'internal' : 'customer', folio: (ticket.folio unless ticket.internal?) }
  end

  def visitor_answer
    return if @visitor.nil?

    PortalChatMessage.joins(:portal_chat).where(portal_chats: { portal_id: @portal.id, visitor_key: visitor_key })
                     .find_by(id: params[:id], role: 'assistant')
  end

  def max_retries = @portal.community['chat_retries'].to_i

  # El artículo que el visitante tiene abierto al preguntar (si lo hay y está publicado en este portal).
  def open_article
    slug = params[:article_slug].presence
    @portal.articles.published.find_by(slug: slug) if slug
  end

  def max_question = @portal.chat_limit(:max_question)

  def over_limit?
    limiter = PortalCommunity::Limiter
    limiter.exceeded?("chat:#{@portal.id}:#{visitor_key}", max: @portal.chat_limit(:questions_per_visitor), period: 1.day) ||
      limiter.exceeded?("chat_portal:#{@portal.id}", max: @portal.chat_limit(:questions_per_portal), period: 1.day)
  end

  # D2: si no supo, se ofrece hablar con una persona por el widget de siempre (si el portal tiene uno).
  def handoff? = @portal.channel_web_widget_id.present?

  def viewer_json
    return { identified: true, name: @visitor.name, via: @visitor.user_id ? 'session' : 'email' } if @visitor

    { identified: false, needs: @portal.dali_portal? ? 'login' : 'email' }
  end

  def messages_json(messages) = PortalCommunity::ChatMessagesJson.new(@portal, company_ids: company_ids).rows(messages)
end
