# frozen_string_literal: true

# Asistente (Dali) — hace lo confirmado de Venta en ruta con las mismas piezas que «Ruta de hoy».
# Se incluye en Assistant::Executor.
module Assistant::RouteRunner
  def run_route_order(payload)
    @tools.route_sales_ready! # módulo prendido y rol con Venta en ruta, también al confirmar

    contact = @tools.contacts.find(payload['contact_id'])
    visit = RouteSales::Day.new(@account, @user, Time.current.in_time_zone(@zone).to_date).visit_for(contact)
    quote = RouteSales::Orders.create!(@account, @user, contact, payload['items'], visit: visit, notes: payload['notes'])
    done("Pedido #{quote.folio} para #{contact.name}", "#{base}/route-orders")
  rescue ArgumentError, ActiveRecord::RecordInvalid, Quotes::Builder::Error => e
    raise Assistant::Executor::Refused, e.message
  end

  def run_no_sale(payload)
    @tools.route_sales_ready!
    contact = @tools.contacts.find(payload['contact_id'])
    visit = RouteSales::Day.new(@account, @user, Time.current.in_time_zone(@zone).to_date).visit_for(contact)
    visit.update!(status: 'no_sale', no_sale_reason: payload['reason']) unless visit.status == 'ordered'
    done("#{contact.name}: no compró", "#{base}/route-day")
  end
end
