# frozen_string_literal: true

# Catálogos › Rutas y flotilla › Rutas (Venta en ruta y reparto): nombre, vendedor, días (0 domingo … 6 sábado) y sus clientes en orden.
#   GET /sales_routes · POST /sales_routes · PATCH /sales_routes/:id { name, user_id, weekdays, active, contact_ids } · DELETE
class Api::V1::Accounts::SalesRoutesController < Api::V1::Accounts::BaseController
  include RouteSalesAccess

  before_action :require_manager
  before_action :set_route, only: %i[update destroy]

  def index
    routes = Current.account.sales_routes.includes(:user, stops: :contact).order(:name)
    render json: { routes: routes.map { |r| route_json(r) },
                   sellers: Current.account.users.order(:name).map { |u| { id: u.id, name: u.name } } }
  end

  def create
    route = Current.account.sales_routes.create!(route_params)
    replace_stops(route) if params.key?(:contact_ids)
    render json: { route: route_json(route.reload) }
  end

  def update
    @route.update!(route_params)
    replace_stops(@route) if params.key?(:contact_ids)
    render json: { route: route_json(@route.reload) }
  end

  def destroy
    @route.destroy!
    head :ok
  end

  private

  def set_route
    @route = Current.account.sales_routes.find(params[:id])
  end

  def route_params = params.permit(:name, :user_id, :active, weekdays: [])

  def replace_stops(route)
    ids = Current.account.contacts.where(id: Array(params[:contact_ids])).pluck(:id)
    ordered = Array(params[:contact_ids]).map(&:to_i).select { |id| ids.include?(id) }.uniq
    SalesRoute.transaction do
      route.stops.delete_all
      ordered.each_with_index { |id, i| route.stops.create!(account: Current.account, contact_id: id, position: i) }
    end
  end

  def route_json(route)
    { id: route.id, name: route.name, user_id: route.user_id, seller: route.user&.name, weekdays: route.weekdays,
      active: route.active, stops: route.stops.map { |s| { contact_id: s.contact_id, name: s.contact.name } } }
  end
end
