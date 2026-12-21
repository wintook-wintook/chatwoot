# Centro de ayuda · Comunidad (F5). Chat con IA del portal: contesta con los artículos del portal y cada respuesta
# se califica 👍/👎 (con motivo opcional en 👎). Quién puede usarlo (D1): en el portal de Dali, con la sesión del panel;
# en los de clientes, con el correo confirmado por código. Una plática por visitante y día, o desde «Nueva conversación».
# Con 👎 el chat vuelve a buscar otra respuesta las veces que diga el portal (community.chat_retries) antes de pedir
# «¿Qué faltó?»: rate contesta retry: true y el portal llama a try_again.
class Public::Api::V1::Portals::ChatsController < Public::Api::V1::Portals::BaseController
  QUESTIONS_PER_VISITOR = 20 # por día
  QUESTIONS_PER_PORTAL = 300 # por día: tope de gasto de OpenAI
  MAX_QUESTION = 500
  SHOWN_MESSAGES = 40

  before_action :portal
  around_action :use_portal_locale
  before_action :ensure_chat_enabled
  before_action :set_visitor

  def show
    chat = todays_chat
    render json: { viewer: viewer_json, handoff: handoff?, messages: chat ? messages_json(chat.messages.last(SHOWN_MESSAGES)) : [] }
  end

  def create
    question = params[:question].to_s.strip
    return render(json: { error: 'identify', viewer: viewer_json }, status: :unauthorized) if @visitor.nil?
    return render(json: { error: 'question' }, status: :unprocessable_entity) unless question.length.between?(2, MAX_QUESTION)
    return render(json: { error: 'too_many' }, status: :too_many_requests) if over_limit?

    reply = answer_and_save(todays_chat || new_chat, question)
    render json: { message: messages_json([reply]).first, handoff: handoff? }
  end

  def rate
    message = visitor_answer
    return head(:not_found) if message.nil?

    before = message.rating
    message.rate!(params[:value].to_s, params[:reason])
    retry_next = before != 'down' && message.retryable?(max_retries)
    PortalCommunity::DaliGap.rating_changed(@portal, message, final: !retry_next)
    render json: { id: message.id, rating: message.rating, retry: retry_next }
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

    chat = todays_chat
    new_chat if chat&.messages&.exists?
    render json: { messages: [] }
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

  def todays_chat
    return if @visitor.nil?

    @portal.portal_chats.where(visitor_key: visitor_key).where(created_at: Time.current.beginning_of_day..).order(:id).last
  end

  def new_chat
    @portal.portal_chats.create!(visitor_key: visitor_key, user_id: @visitor.user_id, author_name: @visitor.name,
                                 author_email: @visitor.email)
  end

  def answer_and_save(chat, question)
    history = chat.messages.to_a
    chat.messages.create!(role: 'user', content: question)
    result = PortalCommunity::ChatAnswer.new(portal: @portal).answer(question, history: history, article: open_article)
    chat.update!(questions_count: chat.questions_count + 1)
    reply = chat.messages.create!(role: 'assistant', content: result.content, article_ids: result.article_ids,
                                  answered: result.answered)
    PortalCommunity::DaliGap.unanswered(@portal, reply) unless reply.answered || result.failed
    reply
  end

  def retry_and_save(message)
    chat = message.portal_chat
    chain = message.attempts_chain
    question = message.question_message
    history = chat.messages.where(id: ...question.id).order(:id).to_a
    result = PortalCommunity::ChatAnswer.new(portal: @portal)
                                        .answer(question.content, history: history, article: open_article, rejected: chain)
    chat.update!(questions_count: chat.questions_count + 1)
    reply = chat.messages.create!(role: 'assistant', content: result.content, article_ids: result.article_ids,
                                  answered: result.answered, retry_of: message, attempt: message.attempt + 1)
    PortalCommunity::DaliGap.no_other(@portal, message) unless reply.answered || result.failed
    reply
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

  def over_limit?
    limiter = PortalCommunity::Limiter
    limiter.exceeded?("chat:#{@portal.id}:#{visitor_key}", max: QUESTIONS_PER_VISITOR, period: 1.day) ||
      limiter.exceeded?("chat_portal:#{@portal.id}", max: QUESTIONS_PER_PORTAL, period: 1.day)
  end

  # D2: si no supo, se ofrece hablar con una persona por el widget de siempre (si el portal tiene uno).
  def handoff? = @portal.channel_web_widget_id.present?

  def viewer_json
    return { identified: true, name: @visitor.name, via: @visitor.user_id ? 'session' : 'email' } if @visitor

    { identified: false, needs: @portal.dali_portal? ? 'login' : 'email' }
  end

  def messages_json(messages)
    ids = messages.flat_map(&:article_ids).uniq
    articles = ids.any? ? @portal.articles.where(id: ids).select(:id, :title, :slug).index_by(&:id) : {}
    messages.map do |m|
      { id: m.id, role: m.role, content: m.content, answered: m.answered, rating: m.rating, attempt: m.attempt,
        retry_of_id: m.retry_of_id,
        sources: m.article_ids.filter_map { |id| source_json(articles[id]) } }
    end
  end

  def source_json(article)
    { title: article.title, url: "/hc/#{@portal.slug}/articles/#{article.slug}" } if article
  end
end
