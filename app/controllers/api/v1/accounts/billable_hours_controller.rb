# frozen_string_literal: true

# Ventas › Horas por cobrar (Plan-Organizador-Sectores F1.3, capacidad :billable_hours). Quien ve Ventas sin
# «solo lo suyo» (o el Administrador); la tarifa de la cuenta la cambia el Administrador.
#   GET   /billable_hours?month=2026-11   { month, rows: [...], totals: { hours, amount }, item: {id,name,price}, items: [...] }
#   POST  /billable_hours/quote           { month, organization_id | contact_id } → { quote_id }
#   PATCH /billable_hours/settings        { billable_item_id } producto del catálogo con la tarifa por omisión
class Api::V1::Accounts::BillableHoursController < Api::V1::Accounts::BaseController
  before_action :require_capability
  before_action :require_viewer
  before_action :require_admin, only: :settings

  def index
    report = BillableHours::Report.new(Current.account, month: params[:month])
    rows = report.rows
    totals = { hours: rows.sum { |r| r[:hours] }.round(2), amount: rows.sum { |r| r[:amount] }.round(2) }
    render json: { month: report.month, rows: rows, totals: totals,
                   item: item_json(BillableHours.item(Current.account)), items: items, can_configure: access_grant.admin? }
  end

  def quote
    report = BillableHours::Report.new(Current.account, month: params[:month])
    row = report.row_for(organization_id: params[:organization_id], contact_id: params[:contact_id])
    quote = BillableHours::QuoteMaker.new(Current.account, current_user, row, report.month).call
    render json: { quote_id: quote.id }, status: :created
  rescue BillableHours::QuoteMaker::Error, Quotes::Builder::Error, ActiveRecord::RecordInvalid => e
    render json: { error: e.message }, status: :unprocessable_entity
  end

  def settings
    item = BillableHours.save_item!(Current.account, params[:billable_item_id])
    render json: { item: item_json(item) }
  rescue ActiveRecord::RecordNotFound
    render json: { error: I18n.t('billable_hours.errors.item') }, status: :unprocessable_entity
  end

  private

  def require_capability
    render_access_denied unless BillableHours.on?(Current.account)
  end

  def require_viewer
    render_access_denied unless access_grant.admin? || (access_grant.allowed?('sales') && !access_grant.own?('sales'))
  end

  def require_admin
    render_access_denied unless access_grant.admin?
  end

  def item_json(item)
    item && { id: item.id, name: item.name, price: item.price.to_f, currency: item.currency }
  end

  # Productos que se pueden usar como tarifa (servicios activos primero).
  def items
    services_first = Arel.sql("CASE WHEN kind = #{CatalogItem.kinds[:service]} THEN 0 ELSE 1 END")
    Current.account.catalog_items.where(active: true).order(services_first, :name).limit(200).map { |item| item_json(item) }
  end
end
