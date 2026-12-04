# frozen_string_literal: true

# Informes › Rentabilidad (Plan-Organizador-Sectores F2 · C-RENTAB, capacidad :profitability). Lo ven el
# Administrador y quien ve Informes; el costo por hora solo lo cambia el Administrador.
#   GET   /profitability?from=2026-10&to=2026-11   → Profitability::Report
#   PATCH /profitability/settings { hourly_cost }
class Api::V1::Accounts::ProfitabilityController < Api::V1::Accounts::BaseController
  before_action :require_capability
  before_action :require_viewer
  before_action :require_admin, only: :settings

  def index
    render json: Profitability::Report.new(Current.account, from: params[:from], to: params[:to]).call
                                      .merge(can_edit_cost: access_grant.admin?)
  end

  def settings
    value = params[:hourly_cost].to_s.delete(',')
    return render json: { error: 'hourly_cost' }, status: :unprocessable_entity unless value.match?(/\A\d+(\.\d+)?\z/)

    Profitability::Report.save_cost!(Current.account, value)
    render json: { hourly_cost: Profitability::Report.hourly_cost(Current.account.reload).to_f }
  end

  private

  def require_capability
    render_access_denied unless Current.account.capability?(:profitability)
  end

  def require_viewer
    render_access_denied unless access_grant.admin? || access_grant.allowed?('reports')
  end

  def require_admin
    render_access_denied unless access_grant.admin?
  end
end
