# Centro de ayuda · Comunidad (F3). 👍 en un comentario publicado (pone o quita) y «¿Te sirvió este artículo?»
# (👍/👎 con motivo opcional en 👎). Un voto por persona: identificada o, si no, con una cookie anónima.
class Public::Api::V1::Portals::CommunityVotesController < Public::Api::V1::Portals::BaseController
  VOTES_PER_IP = 60
  VOTE_WINDOW = 10.minutes

  include PortalCommunityContext
  before_action :limit_votes

  def vote
    comment = @article.portal_comments.approved.find_by(id: params[:id])
    return head(:not_found) if comment.nil?
    return render(json: { error: 'own' }, status: :unprocessable_entity) if comment.written_by?(@visitor)

    key = voter_key(create: true)
    vote = comment.votes.find_by(voter_key: key)
    vote ? vote.destroy! : comment.votes.create!(voter_key: key)
    render json: { id: comment.id, voted: vote.nil?, votes_count: comment.reload.votes_count }
  rescue ActiveRecord::RecordNotUnique
    render json: { id: comment.id, voted: true, votes_count: comment.reload.votes_count }
  end

  def feedback
    return render(json: { error: 'value' }, status: :unprocessable_entity) unless ArticleFeedback::VALUES.include?(params[:value])

    record = @article.article_feedbacks.find_or_initialize_by(voter_key: voter_key(create: true))
    record.assign_attributes(portal: @portal, value: params[:value], reason: params[:reason], user_id: @visitor&.user_id)
    if record.save
      render json: { mine: record.value }
    else
      render json: { error: 'invalid', messages: record.errors.full_messages }, status: :unprocessable_entity
    end
  end

  private

  def limit_votes
    return unless PortalCommunity::Limiter.exceeded?("vote_ip:#{request.remote_ip}", max: VOTES_PER_IP, period: VOTE_WINDOW)

    render json: { error: 'too_many' }, status: :too_many_requests
  end
end
