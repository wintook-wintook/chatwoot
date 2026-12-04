# frozen_string_literal: true

# Informes › Calificaciones (Plan-Organizador-Sectores F1.5, capacidad :case_survey). Lo ven el Administrador y
# quien ve Informes o Servicio completo.
#   GET /case_ratings?month=2026-11 → CaseRatings::Report
class Api::V1::Accounts::CaseRatingsController < Api::V1::Accounts::BaseController
  before_action :require_capability
  before_action :require_viewer

  def index
    render json: CaseRatings::Report.new(Current.account, month: params[:month]).call
  end

  private

  def require_capability
    render_access_denied unless Current.account.capability?(:case_survey)
  end

  def require_viewer
    render_access_denied unless access_grant.admin? || access_grant.allowed?('reports') ||
                                (access_grant.allowed?('service') && !access_grant.own?('service'))
  end
end
