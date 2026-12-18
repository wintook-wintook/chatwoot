# frozen_string_literal: true

# Tablero de control — lo que propusieron los indicadores: verlo y aprobarlo o descartarlo con un toque (el
# Administrador o el dueño del tablero). Al aprobar una tarea se crea (Bi::Interventions).
class Api::V1::Accounts::BiInterventionsController < Api::V1::Accounts::BaseController
  include ControlBoardAccess

  before_action :require_control_board
  before_action :set_intervention, only: %i[approve reject]

  def index
    boards = BiDashboard.visible_for(Current.account_user).map(&:id)
    scope = Current.account.bi_interventions.joins(:bi_indicator).where(bi_indicators: { bi_dashboard_id: boards })
    scope = scope.where(status: params[:status]) if params[:status].present?
    render json: scope.includes(:decided_by, bi_indicator: :bi_dashboard).order(created_at: :desc).limit(50).map { |i| Bi::Interventions.as_json(i) }
  end

  def approve
    task = Bi::Interventions.approve!(@intervention, current_user)
    render json: Bi::Interventions.as_json(@intervention).merge(task_path: "/app/accounts/#{Current.account.id}/tickets/tasks", task_id: task.id)
  rescue Bi::Interventions::Refused, ActiveRecord::RecordInvalid => e
    bi_error(e)
  end

  def reject
    Bi::Interventions.reject!(@intervention, current_user)
    render json: Bi::Interventions.as_json(@intervention)
  rescue Bi::Interventions::Refused => e
    bi_error(e)
  end

  private

  def set_intervention
    @intervention = Current.account.bi_interventions.find(params[:id])
    return if Bi::Interventions.can_decide?(@intervention, Current.account_user)

    render json: { error: I18n.t('bi.errors.not_visible') }, status: :forbidden
  end
end
