# frozen_string_literal: true

# Venta en ruta › Ruta de hoy: los clientes que le tocan a un vendedor ese día (los de sus rutas que se recorren ese día
# de la semana, en orden, más los que agregó) con su visita: pendiente, con pedido o «no compró» con motivo.
class RouteSales::Day
  def initialize(account, user, date)
    @account = account
    @user = user
    @date = date
  end

  def call
    visits.map { |visit| row(visit) }
  end

  # La visita del día para ese cliente (la crea si hace falta).
  def visit_for(contact, route = nil)
    RouteVisit.find_or_create_by!(account: @account, user: @user, contact: contact, visit_on: @date) do |v|
      v.sales_route = route
    end
  end

  private

  def visits
    order = planned_contact_ids
    @account.route_visits.where(user_id: @user.id, visit_on: @date).includes(:contact, :quote, :sales_route)
            .sort_by { |v| [order.index(v.contact_id) || 9999, v.id] }
  end

  # Crea las visitas de las rutas que tocan hoy y regresa sus clientes en el orden del recorrido.
  def planned_contact_ids
    routes = @account.sales_routes.active.where(user_id: @user.id).includes(stops: :contact).select { |r| r.runs_on?(@date) }
    routes.flat_map { |route| route.stops.map { |stop| visit_for(stop.contact, route).contact_id } }
  end

  def row(visit)
    contact = visit.contact
    { visit_id: visit.id, contact_id: contact.id, name: contact.name, phone: contact.phone_number,
      address: RouteSales::DriverLink.address(contact),
      route: visit.sales_route&.name, status: visit.status, no_sale_reason: visit.no_sale_reason,
      order: visit.quote && { id: visit.quote.id, folio: visit.quote.folio, total: visit.quote.total.to_f } }
  end
end
