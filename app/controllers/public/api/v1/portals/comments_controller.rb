# Centro de ayuda · Comunidad (F1). Comentarios al final de un artículo del portal público.
# Solo responde si el portal prendió «Comentarios en los artículos» (F0). Quien escribe ve sus
# comentarios pendientes de aprobar; los demás solo ven los aprobados.
class Public::Api::V1::Portals::CommentsController < Public::Api::V1::Portals::BaseController
  POSTS_PER_WINDOW = 5
  POST_WINDOW = 10.minutes
  LIST_LIMIT = 300

  include PortalCommunityContext

  def index
    comments = visible_comments.to_a
    replies = comments.select(&:parent_id).group_by(&:parent_id)
    render json: {
      viewer: viewer_json,
      moderation: @portal.community['moderation'],
      my_votes: my_votes(comments),
      feedback: { mine: my_feedback },
      comments: comments.reject(&:parent_id).map { |c| comment_json(c, replies[c.id].to_a) }
    }
  end

  def create
    return render(json: { error: 'identify', viewer: viewer_json }, status: :unauthorized) if @visitor.nil?
    return render(json: { error: 'too_many' }, status: :too_many_requests) if too_many_posts?
    return render(json: { error: 'parent' }, status: :unprocessable_entity) if params[:parent_id].present? && reply_parent.nil?

    comment = build_comment
    if comment.save
      # Del foro al chat (F0): si suena a problema de su cuenta, se le invita a revisarlo en el chat (solo a él).
      hint = PortalCommunity::SupportHint.kind(@portal, @visitor, comment.body)
      render json: { comment: comment_json(comment, []),
                     support_hint: hint.present?, support_hint_kind: hint }, status: :created
    else
      render json: { error: 'invalid', messages: comment.errors.full_messages }, status: :unprocessable_entity
    end
  end

  private

  def visible_comments
    scope = @article.portal_comments.approved
    scope = scope.or(@article.portal_comments.where(status: 'pending').where(mine_condition)) if @visitor
    scope.chronological.limit(LIST_LIMIT)
  end

  # F3: lo que esta persona ya votó (identificada o con su cookie anónima).
  def my_votes(comments)
    key = voter_key
    key ? PortalCommentVote.where(portal_comment_id: comments.map(&:id), voter_key: key).pluck(:portal_comment_id) : []
  end

  def my_feedback
    key = voter_key
    key ? @article.article_feedbacks.find_by(voter_key: key)&.value : nil
  end

  def mine_condition
    @visitor.user_id ? { user_id: @visitor.user_id } : { author_email: @visitor.email }
  end

  def too_many_posts?
    PortalCommunity::Limiter.exceeded?("post:#{@portal.id}:#{@visitor.key}", max: POSTS_PER_WINDOW, period: POST_WINDOW)
  end

  def build_comment
    @article.portal_comments.new(
      portal: @portal, account_id: @portal.account_id, parent: reply_parent,
      kind: params[:kind].presence || 'opinion', body: params[:body],
      status: @portal.community['moderation'] == 'after' ? 'approved' : 'pending',
      author_name: @visitor.name, author_email: @visitor.email, user_id: @visitor.user_id
    )
  end

  # Solo se responde a un comentario aprobado y de primer nivel del mismo artículo.
  def reply_parent
    return if params[:parent_id].blank?

    @reply_parent ||= @article.portal_comments.approved.top_level.find_by(id: params[:parent_id])
  end

  def viewer_json
    return { identified: true, name: @visitor.name, via: @visitor.user_id ? 'session' : 'email' } if @visitor

    { identified: false, needs: @portal.dali_portal? ? 'login' : 'email' }
  end

  def comment_json(comment, replies)
    {
      id: comment.id, kind: comment.kind, body: comment.body, author: comment.public_author,
      status: comment.status, solution: comment.solution, votes_count: comment.votes_count,
      created_at: comment.created_at.to_i, mine: comment.written_by?(@visitor),
      replies: replies.map { |r| comment_json(r, []) }
    }
  end
end
