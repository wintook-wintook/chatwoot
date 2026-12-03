# frozen_string_literal: true

# Venta en ruta — la liga fija de cada chofer (/chofer/:token). El chofer la guarda una vez en su celular y ahí ve los
# repartos abiertos que le tocan (hasta hoy). Funciona sin señal: la página guarda el reparto en el celular y manda lo
# que marcó cuando hay señal (Public::DriversController#sync). «Cambiar liga» invalida la anterior.
module RouteSales::DriverLink
  module_function

  def url(contact) = "#{ENV.fetch('FRONTEND_URL', '')}/chofer/#{token_for!(contact)}"

  def token_for!(contact)
    return contact.driver_token if contact.driver_token.present?

    contact.update_columns(driver_token: SecureRandom.urlsafe_base64(24)) # rubocop:disable Rails/SkipsModelValidations
    contact.driver_token
  end

  def reset!(contact)
    contact.update_columns(driver_token: SecureRandom.urlsafe_base64(24)) # rubocop:disable Rails/SkipsModelValidations
    contact.driver_token
  end

  def find(token)
    Contact.find_by(driver_token: token.to_s) if token.to_s.length >= 20
  end

  # Los repartos abiertos del chofer hasta hoy, con lo que la página necesita para trabajar sin señal.
  def runs(contact)
    contact.account.delivery_runs.where(driver_id: contact.id, status: 'open').where(run_on: ..Time.zone.today)
           .includes(:customer_asset, stops: { quote: %i[contact items] }).order(:run_on, :id)
  end

  def data(contact)
    { driver: contact.name, account: contact.account.name, generated_at: Time.current.iso8601,
      runs: runs(contact).map { |run| run_data(run) } }
  end

  def run_data(run)
    { id: run.id, run_on: run.run_on.iso8601, truck: run.customer_asset&.display_name,
      stops: run.stops.map { |stop| stop_data(stop) } }
  end

  def stop_data(stop)
    quote = stop.quote
    contact = quote.contact
    { id: stop.id, position: stop.position, folio: quote.folio, total: quote.total.to_f, status: stop.status,
      collected: stop.collected.to_f, payment_method: stop.payment_method, received_by: stop.received_by, note: stop.note,
      client: contact&.name, phone: contact&.phone_number, address: address(contact),
      items: quote.items.map { |i| { description: i.description, quantity: i.quantity.to_f } } }
  end

  def address(contact)
    return unless contact

    contact.additional_attributes.to_h.values_at('address', 'city').compact_blank.join(', ').presence ||
      contact.organization&.address.presence
  end

  # Lo que marcó el chofer (quizá sin señal): cada entrega una vez; si la oficina ya la marcó, gana la primera.
  def sync!(contact, marks)
    runs = runs(contact).index_by(&:id)
    results = Array(marks).map { |mark| apply(runs, mark.to_h.symbolize_keys) }
    # Reportó: la oficina ve «Último reporte» y sabe que no trae nada atrasado.
    runs.each_value { |run| run.update_columns(last_report_at: Time.current) } # rubocop:disable Rails/SkipsModelValidations
    results
  end

  def apply(runs, mark)
    stop = runs.values.lazy.filter_map { |run| run.stops.find { |s| s.id == mark[:stop_id].to_i } }.first
    return { stop_id: mark[:stop_id], result: 'not_found' } unless stop
    return { stop_id: stop.id, result: 'already' } if stop.done?

    RouteSales::Runs.mark!(stop, mark)
    { stop_id: stop.id, result: 'ok' }
  rescue ArgumentError => e
    { stop_id: mark[:stop_id], result: 'error', error: e.message }
  end
end
