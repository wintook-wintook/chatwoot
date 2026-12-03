# frozen_string_literal: true

# Ventas › Ruta de hoy (Venta en ruta y reparto): los clientes del vendedor ese día y sus visitas; levantar pedido o
# «no compró» con motivo. El vendedor ve el suyo; quien ve todo Ventas elige de quién (?user_id).
#   GET  /route_day?date=&user_id=
#   POST /route_day/visits { contact_id }                          agrega un cliente al día
#   POST /route_day/visits/:id/no_sale { reason }
#   POST /route_day/orders { contact_id, date, user_id, client_ref, items: [{ catalog_item_id, quantity, unit_price }], notes }
#        levanta el pedido; el celular lo guarda si no hay señal y lo manda después con client_ref (no se duplica)
#   GET  /route_day/catalog                                        productos activos para vender sin señal
class Api::V1::Accounts::RouteDayController < Api::V1::Accounts::BaseController
  include RouteSalesAccess

  before_action :require_sales

  def show
    render json: { date: date, user: seller.name, rows: day.call, can_pick_seller: manager?,
                   sellers: manager? ? Current.account.users.order(:name).map { |u| { id: u.id, name: u.name } } : [] }
  end

  def add_visit
    visit = day.visit_for(Current.account.contacts.find(params[:contact_id]))
    render json: { visit_id: visit.id }
  end

  def no_sale
    visit = visits.find(params[:id])
    reason = RouteVisit::NO_SALE_REASONS.include?(params[:reason]) ? params[:reason] : 'other'
    visit.update!(status: 'no_sale', no_sale_reason: reason) unless visit.status == 'ordered'
    head :ok
  end

  def order
    contact = Current.account.contacts.find(params[:contact_id])
    visit = day.visit_for(contact)
    quote = RouteSales::Orders.create!(Current.account, seller, contact, order_items, visit: visit, notes: params[:notes],
                                                                                      client_ref: params[:client_ref])
    render json: { order: { id: quote.id, folio: quote.folio, total: quote.total.to_f } }
  rescue ArgumentError, ActiveRecord::RecordInvalid, Quotes::Builder::Error => e
    render_error(e)
  end

  CATALOG_LIMIT = 3000

  def catalog
    items = Current.account.catalog_items.active.ordered.limit(CATALOG_LIMIT)
    render json: { catalog: items.map { |i| { id: i.id, name: i.name, sku: i.sku, price: i.price.to_f, unit: i.unit } },
                   truncated: items.size >= CATALOG_LIMIT }
  end

  private

  def date = parse_date(params[:date], Time.zone.today)

  def seller
    @seller ||= manager? && params[:user_id].present? ? Current.account.users.find(params[:user_id]) : current_user
  end

  def day = RouteSales::Day.new(Current.account, seller, date)

  def visits = Current.account.route_visits.where(user_id: seller.id)

  def order_items = Array(params[:items]).map { |i| i.permit(:catalog_item_id, :quantity, :unit_price).to_h }
end
