# frozen_string_literal: true

# Tablero de control — «Lo que pediste y no hay» (casos B, C y D): el Administrador las ve en el Constructor ›
# Tableros y las marca como atendidas o descartadas. Nosotros las vemos en el Súper Administrador › Constructor.
class Api::V1::Accounts::BiRequestsController < Api::V1::Accounts::BaseController
  include ControlBoardAccess

  before_action :require_board_admin

  def index
    scope = Current.account.bi_requests.includes(:user).order(created_at: :desc)
    scope = scope.where(status: params[:status]) if params[:status].present?
    render json: scope.limit(100).map { |r| json(r) }
  end

  def update
    request = Current.account.bi_requests.find(params[:id])
    request.update!(status: params[:status])
    render json: json(request)
  rescue ActiveRecord::RecordInvalid => e
    bi_error(e)
  end

  private

  def json(request)
    request.slice(:id, :question, :case_kind, :missing, :source, :status, :created_at).merge(user: request.user&.name)
  end
end
