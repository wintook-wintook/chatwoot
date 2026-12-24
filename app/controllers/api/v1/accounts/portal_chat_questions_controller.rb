# Centro de ayuda · Comunidad (F6). Reporte del chat del portal: preguntas que no supo contestar y respuestas con 👎,
# con la pregunta, la respuesta, el motivo y los artículos que citó, para corregir o escribir el artículo.
# «Ya lo revisé» la saca de la lista. Mismos permisos que moderar comentarios.
#   GET   …/portals/:portal_id/chat_questions?view=unanswered|down&page=
#   PATCH …/portals/:portal_id/chat_questions/:id   (marca revisada)
class Api::V1::Accounts::PortalChatQuestionsController < Api::V1::Accounts::BaseController
  VIEWS = %w[unanswered down].freeze
  PER_PAGE = 25

  before_action :portal
  before_action :check_authorization

  def index
    view = params[:view].presence_in(VIEWS) || 'unanswered'
    scope = pending_scope(view).includes(:portal_chat).order(created_at: :desc)
    page = [params[:page].to_i, 1].max
    messages = scope.offset((page - 1) * PER_PAGE).limit(PER_PAGE).to_a
    render json: { payload: rows(messages),
                   meta: { view: view, total: scope.count, per_page: PER_PAGE,
                           counts: VIEWS.index_with { |v| pending_scope(v).count } } }
  end

  def update
    message = chats_scope.find(params[:id])
    message.review!(by: Current.user)
    head :ok
  end

  private

  def portal
    @portal ||= Current.account.portals.find_by!(slug: params[:portal_id])
  end

  def check_authorization
    authorize(@portal, :index?, policy_class: PortalCommentPolicy)
  end

  def chats_scope
    PortalChatMessage.answers.joins(:portal_chat).where(portal_chats: { portal_id: @portal.id })
  end

  def pending_scope(view)
    scope = chats_scope.unreviewed
    view == 'down' ? scope.rated_down : scope.unanswered.where(rating: [nil, 'up'])
  end

  def rows(messages)
    articles = @portal.articles.includes(:category).where(id: messages.flat_map(&:article_ids).uniq).index_by(&:id)
    messages.map do |m|
      { id: m.id, chat_id: m.portal_chat_id, question: m.question, answer: m.content,
        answered: m.answered, rating: m.rating, reason: m.reason, attempt: m.attempt,
        author_name: m.portal_chat.author_name, created_at: m.created_at.to_i, case_ticket: case_json(m),
        articles: m.article_ids.filter_map { |id| article_json(articles[id]) } }
    end
  end

  # El caso que se levantó por esta pregunta (vive en la primera respuesta de la cadena; docs/centro_ayuda_casos_plan.md).
  def case_json(message)
    ticket = message.attempts_chain.last.case_ticket
    { id: ticket.id, folio: ticket.folio.presence || "##{ticket.id}" } if ticket
  end

  def article_json(article)
    return unless article

    { id: article.id, title: article.title, slug: article.slug, locale: article.category&.locale || @portal.default_locale }
  end
end
