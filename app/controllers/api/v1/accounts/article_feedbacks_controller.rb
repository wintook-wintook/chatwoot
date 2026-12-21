# Centro de ayuda · Comunidad (F3). «¿Te sirvió este artículo?» por artículo: 👍, 👎 y los últimos motivos.
# F6: suma también las respuestas del chat que citaron el artículo (chat_up / chat_down). Los artículos con más 👎
# (de los dos lados) primero. Mismos permisos que moderar comentarios.
class Api::V1::Accounts::ArticleFeedbacksController < Api::V1::Accounts::BaseController
  LIMIT = 100
  REASONS_PER_ARTICLE = 3

  before_action :portal
  before_action :check_authorization

  def index
    tally = vote_tally
    chat = chat_tally
    ids = (tally.keys + chat.keys).uniq
    reasons = latest_reasons(ids)
    articles = @portal.articles.includes(:category).where(id: ids).index_by(&:id)

    rows = ids.filter_map { |id| row(articles[id], tally[id], chat[id], reasons[id]) if articles[id] }
    render_rows(sorted(rows))
  end

  private

  def portal
    @portal ||= Current.account.portals.find_by!(slug: params[:portal_id])
  end

  def check_authorization
    authorize(@portal, :index?, policy_class: PortalCommentPolicy)
  end

  def sorted(rows) = rows.sort_by { |r| [-(r[:down] + r[:chat_down]), r[:up] + r[:chat_up]] }.first(LIMIT)

  def row(article, votes, chat_votes, reasons)
    { article: article_json(article), up: votes['up'], down: votes['down'],
      chat_up: chat_votes['up'], chat_down: chat_votes['down'], reasons: reasons.to_a }
  end

  def render_rows(rows)
    render json: { payload: rows, meta: { up: rows.sum { |r| r[:up] }, down: rows.sum { |r| r[:down] } } }
  end

  # F6: { article_id => { 'up' => n, 'down' => n } } de las respuestas calificadas del chat que citaron el artículo.
  def chat_tally
    tally = Hash.new { |h, k| h[k] = { 'up' => 0, 'down' => 0 } }
    PortalChatMessage.answers.joins(:portal_chat).where(portal_chats: { portal_id: @portal.id }).where.not(rating: nil)
                     .pluck(:article_ids, :rating).each { |ids, rating| ids.to_a.each { |id| tally[id][rating] += 1 } }
    tally
  end

  # { article_id => { 'up' => n, 'down' => n } }
  def vote_tally
    tally = Hash.new { |h, k| h[k] = { 'up' => 0, 'down' => 0 } }
    @portal.article_feedbacks.group(:article_id, :value).count.each { |(article_id, value), n| tally[article_id][value] = n }
    tally
  end

  def latest_reasons(article_ids)
    @portal.article_feedbacks.down.where(article_id: article_ids).where.not(reason: nil)
           .order(created_at: :desc).limit(LIMIT * REASONS_PER_ARTICLE)
           .group_by(&:article_id)
           .transform_values { |list| list.first(REASONS_PER_ARTICLE).map { |f| { text: f.reason, created_at: f.created_at.to_i } } }
  end

  def article_json(article)
    { id: article.id, title: article.title, slug: article.slug, locale: article.category&.locale || @portal.default_locale }
  end
end
