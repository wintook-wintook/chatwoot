# Centro de ayuda · Comunidad (F2). Moderación de los comentarios de un portal: listar por estado y
# aprobar, rechazar, ocultar o marcar «solución».
class Api::V1::Accounts::PortalCommentsController < Api::V1::Accounts::BaseController
  PER_PAGE = 25

  before_action :portal
  before_action :check_authorization
  before_action :fetch_comment, only: [:update]

  def index
    scope = @portal.portal_comments
    scope = scope.where(article_id: params[:article_id]) if params[:article_id].present?
    @counts = PortalComment::STATUSES.index_with(0).merge(scope.group(:status).count)
    filtered = scope.where(status: current_status)
    @total = filtered.count
    @current_page = [params[:page].to_i, 1].max
    @comments = filtered.includes(:article, :user, :moderated_by, :parent)
                        .order(created_at: current_status == 'pending' ? :asc : :desc)
                        .page(@current_page).per(PER_PAGE)
  end

  def update
    @comment.moderate!(by: Current.user, status: update_status, solution: params[:solution])
  rescue ActiveRecord::RecordInvalid => e
    render json: { error: e.record.errors.full_messages.to_sentence }, status: :unprocessable_entity
  end

  private

  def portal
    @portal ||= Current.account.portals.find_by!(slug: params[:portal_id])
  end

  def check_authorization
    authorize(@portal, policy_class: PortalCommentPolicy)
  end

  def fetch_comment
    @comment = @portal.portal_comments.find(params[:id])
  end

  def current_status
    PortalComment::STATUSES.include?(params[:status]) ? params[:status] : 'pending'
  end

  def update_status
    return if params[:status].blank?
    return params[:status] if PortalComment::STATUSES.include?(params[:status])

    raise ActionController::BadRequest, 'status'
  end
end
