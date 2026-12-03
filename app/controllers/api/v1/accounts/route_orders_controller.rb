# frozen_string_literal: true

# Ventas › Pedidos (Venta en ruta y reparto): los pedidos levantados (cotizaciones con order_status). El vendedor ve los
# suyos; quien ve todo Ventas, todos.
#   GET  /route_orders?status=&from=&to=&user_id=  ·  POST /route_orders/:id/cancel (solo «por surtir»)
class Api::V1::Accounts::RouteOrdersController < Api::V1::Accounts::BaseController
  include RouteSalesAccess

  before_action :require_sales

  def index
    list = filtered.includes(:contact, :assignee, :route_visit).order(created_at: :desc).limit(300).to_a
    render json: { orders: list.map { |q| order_json(q) }, total: list.sum(&:total).to_f, can_manage: manager? }
  end

  def cancel
    RouteSales::Orders.cancel!(orders.find(params[:id]))
    head :ok
  rescue ArgumentError => e
    render_error(e)
  end

  private

  def orders
    scope = Current.account.quotes.orders
    manager? ? scope : scope.where(assignee_id: current_user.id)
  end

  def filtered
    scope = orders
    scope = scope.where(order_status: params[:status]) if Quote::ORDER_STATUSES.include?(params[:status])
    scope = scope.where(assignee_id: params[:user_id]) if manager? && params[:user_id].present?
    filter_dates(scope)
  end

  def filter_dates(scope)
    from = parse_date(params[:from])
    to = parse_date(params[:to])
    scope = scope.where(created_at: from.beginning_of_day..) if from
    to ? scope.where(created_at: ..to.end_of_day) : scope
  end

  def order_json(quote)
    { id: quote.id, folio: quote.folio, contact: quote.contact&.name, contact_id: quote.contact_id, seller: quote.assignee&.name,
      total: quote.total.to_f, currency: quote.currency, order_status: quote.order_status, created_at: quote.created_at }
  end
end
