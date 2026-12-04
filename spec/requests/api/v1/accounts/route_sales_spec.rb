# frozen_string_literal: true

require 'rails_helper'

# Venta en ruta y reparto: flotilla, rutas, ruta de hoy con pedido, reparto con la liga del chofer y liquidación.
RSpec.describe 'Venta en ruta y reparto' do
  let(:account) { create(:account, locale: 'es') }
  let(:admin) { create(:user, account: account, role: :administrator, name: 'Ana Dueña') }
  let(:seller) { create(:user, account: account, role: :agent, name: 'Luis Ventas') }
  let(:headers) { admin.create_new_auth_token }
  let(:api) { "/api/v1/accounts/#{account.id}" }
  let!(:own) { account.organizations.create!(name: 'Mi empresa', internal_use: true) }
  let(:client) { create(:contact, account: account, name: 'Abarrotes López', phone_number: '+5215500000001') }
  let(:water) { account.catalog_items.create!(name: 'Caja de agua', kind: :product, price: 100, active: true) }
  let(:truck_type) { EquipmentType.create!(account_id: account.id, name: 'Camión', plural: 'Camiones') }

  before do
    seller_role = AccessRole.for_account(account).find { |r| r.key == 'seller' }
    account.account_users.find_by(user: seller).update!(access_role: seller_role)
  end

  def day_for(user, date = Time.zone.today) = get("#{api}/route_day", params: { date: date.iso8601 }, headers: user.create_new_auth_token)

  it 'flotilla: el chofer es contacto de tu empresa y el camión un equipo de tu empresa' do
    post "#{api}/fleet/drivers", params: { name: 'Pedro Chofer', phone_number: '+5215511112222' }, headers: headers, as: :json
    driver_id = response.parsed_body.dig('driver', 'id')
    post "#{api}/fleet/trucks", params: { equipment_type_id: truck_type.id, identifier: 'CAM-3', default_driver_id: driver_id },
                                headers: headers, as: :json
    get "#{api}/fleet", headers: headers
    body = response.parsed_body
    expect(body['drivers'].pluck('name')).to eq(['Pedro Chofer'])
    expect(body['trucks'].sole).to include('identifier' => 'CAM-3', 'default_driver' => 'Pedro Chofer')
    expect(Contact.find(driver_id).organization_id).to eq(own.id)
  end

  it 'flotilla: el WhatsApp del chofer se acepta con espacios y sin lada; si es de un cliente, avisa con su nombre' do
    post "#{api}/fleet/drivers", params: { name: 'JUAN', phone_number: '312 118 6229' }, headers: headers, as: :json
    expect(response.parsed_body.dig('driver', 'phone_number')).to eq('+523121186229')

    customer = account.organizations.create!(name: 'Cliente SA')
    create(:contact, account: account, name: 'Luisa Compras', phone_number: '+523121110000', organization: customer)
    post "#{api}/fleet/drivers", params: { name: 'Otro', phone_number: '3121110000' }, headers: headers, as: :json
    expect(response.parsed_body['error']).to include('Luisa Compras')
  end

  it 'flotilla: un equipo de tu empresa se vuelve de reparto (o deja de serlo); uno de un cliente, no' do
    contact = RouteSales::Fleet.owner_contact(account)
    van = CustomerAsset.create!(account: account, contact: contact, organization: own, equipment_type: truck_type, name: 'Camioneta')
    get "#{api}/fleet", headers: headers
    expect(response.parsed_body['available'].pluck('id')).to eq([van.id])

    post "#{api}/fleet/assets/#{van.id}/delivery", params: { on: true }, headers: headers, as: :json
    get "#{api}/fleet", headers: headers
    expect(response.parsed_body['trucks'].pluck('id')).to eq([van.id])
    post "#{api}/fleet/assets/#{van.id}/delivery", params: { on: false }, headers: headers, as: :json
    expect(van.reload.delivery_vehicle).to be(false)

    customer = account.organizations.create!(name: 'Cliente SA')
    theirs = CustomerAsset.create!(account: account, contact: create(:contact, account: account, organization: customer),
                                   organization: customer, name: 'Del cliente')
    expect(theirs.update(delivery_vehicle: true)).to be(false)
    post "#{api}/fleet/assets/#{theirs.id}/delivery", params: { on: true }, headers: headers, as: :json
    expect(response).to have_http_status(:not_found)
  end

  it 'ruta de hoy: los clientes del día, pedido levantado y «no compró»' do
    other = create(:contact, account: account, name: 'Tienda Juárez')
    post "#{api}/sales_routes", params: { name: 'Ruta Norte', user_id: seller.id, weekdays: [Time.zone.today.wday],
                                          contact_ids: [client.id, other.id] }, headers: headers, as: :json
    day_for(seller)
    rows = response.parsed_body['rows']
    expect(rows.pluck('name')).to eq(['Abarrotes López', 'Tienda Juárez'])

    post "#{api}/route_day/orders", params: { contact_id: client.id, items: [{ catalog_item_id: water.id, quantity: 10 }] },
                                    headers: seller.create_new_auth_token, as: :json
    expect(response.parsed_body.dig('order', 'total')).to be > 0
    post "#{api}/route_day/visits/#{rows.last['visit_id']}/no_sale", params: { reason: 'has_stock' },
                                                                     headers: seller.create_new_auth_token, as: :json
    day_for(seller)
    expect(response.parsed_body['rows'].pluck('status')).to eq(%w[ordered no_sale])
    expect(Quote.orders.where(account_id: account.id).sole).to have_attributes(order_status: 'to_fulfill', assignee_id: seller.id)
  end

  it 'reparto: la liga del chofer marca entregas y cobros; al liquidar queda la diferencia y lo a crédito va a Cobranza' do
    first = RouteSales::Orders.create!(account, seller, client, [{ 'catalog_item_id' => water.id, 'quantity' => 2 }])
    second = RouteSales::Orders.create!(account, seller, create(:contact, account: account, name: 'Tienda Juárez'),
                                        [{ 'catalog_item_id' => water.id, 'quantity' => 1 }])
    driver = RouteSales::Fleet.create_driver!(account, name: 'Pedro Chofer', phone_number: '+5215511112222')
    post "#{api}/delivery_runs", params: { run_on: Time.zone.today.iso8601, driver_id: driver.id, quote_ids: [first.id, second.id] },
                                 headers: headers, as: :json
    run = DeliveryRun.find(response.parsed_body.dig('run', 'id'))
    expect(first.reload.order_status).to eq('in_delivery')

    stops = run.stops.order(:position).to_a
    post "/reparto/#{run.token}/entregas/#{stops.first.id}", params: { status: 'delivered', collected: first.total, payment_method: 'cash' }
    post "/reparto/#{run.token}/entregas/#{stops.last.id}", params: { status: 'delivered', collected: 0, payment_method: 'credit' }
    get "/reparto/#{run.token}"
    expect(response).to redirect_to("/chofer/#{driver.reload.driver_token}") # con chofer: su liga fija
    expect(account.receivables.sole.total).to eq(second.reload.total)

    post "#{api}/delivery_runs/#{run.id}/settle", params: { cash_counted: first.total - 10 }, headers: headers, as: :json
    summary = response.parsed_body.dig('run', 'summary')
    expect(summary).to include('delivered' => 2, 'difference' => -10.0)
    expect(run.reload.status).to eq('settled')

    get "#{api}/route_sales_report", params: { from: Time.zone.today.iso8601, to: Time.zone.today.iso8601 }, headers: headers
    expect(response.parsed_body['drivers'].sole).to include('driver' => 'Pedro Chofer', 'delivered' => 2)
  end

  it 'sin señal: el pedido que llega dos veces no se duplica y respeta el precio con el que se levantó' do
    params = { contact_id: client.id, client_ref: 'cel-123', date: Time.zone.today.iso8601,
               items: [{ catalog_item_id: water.id, quantity: 1, unit_price: 90 }] }
    2.times { post "#{api}/route_day/orders", params: params, headers: seller.create_new_auth_token, as: :json }
    expect(Quote.orders.where(account_id: account.id).count).to eq(1)
    order = Quote.orders.where(account_id: account.id).sole
    expect(order.items.sole.unit_price).to eq(90)
    expect(order.notes).to include('Caja de agua')
  end

  it 'el supervisor captura por otro vendedor: el pedido y el «no compró» quedan a nombre del vendedor y su día' do
    tomorrow = Time.zone.tomorrow
    visit = RouteSales::Day.new(account, seller, tomorrow).visit_for(create(:contact, account: account))
    post "#{api}/route_day/visits/#{visit.id}/no_sale", params: { reason: 'closed', user_id: seller.id }, headers: headers, as: :json
    expect(visit.reload.status).to eq('no_sale')
    post "#{api}/route_day/orders", params: { contact_id: client.id, date: tomorrow.iso8601, user_id: seller.id,
                                              items: [{ catalog_item_id: water.id, quantity: 1 }] }, headers: headers, as: :json
    expect(RouteVisit.find_by(contact: client)).to have_attributes(user_id: seller.id, visit_on: tomorrow, status: 'ordered')
  end

  it 'liga fija del chofer: ve su reparto, manda lo marcado sin señal (una vez) y «Cambiar liga» invalida la anterior' do
    order = RouteSales::Orders.create!(account, seller, client, [{ 'catalog_item_id' => water.id, 'quantity' => 1 }])
    driver = RouteSales::Fleet.create_driver!(account, name: 'Pedro Chofer', phone_number: '+5215511112222')
    run = RouteSales::Runs.create!(account, admin, run_on: Time.zone.today, driver_id: driver.id, quote_ids: [order.id])
    token = RouteSales::DriverLink.token_for!(driver)

    get "/chofer/#{token}"
    expect(response).to have_http_status(:ok)
    get '/chofer/sw.js' # abre sin señal: el celular guarda la página
    expect(response.headers['Service-Worker-Allowed']).to eq('/chofer/')
    get "/chofer/#{token}/datos"
    stop_id = response.parsed_body['runs'].sole['stops'].sole['id']

    # La oficina intenta liquidar antes de que el chofer reporte: avisa
    post "#{api}/delivery_runs/#{run.id}/settle", params: { cash_counted: 0 }, headers: headers, as: :json
    expect(response).to have_http_status(:unprocessable_entity)

    mark = { stop_id: stop_id, status: 'delivered', collected: order.total, payment_method: 'cash', received_by: 'Don Juan' }
    2.times { post "/chofer/#{token}/enviar", params: { marks: [mark] }, as: :json }
    expect(response.parsed_body['results'].sole['result']).to eq('already')
    expect(run.reload.last_report_at).to be_present
    expect(order.reload.order_status).to eq('delivered')

    post "#{api}/fleet/drivers/#{driver.id}/reset_link", headers: headers, as: :json
    get "/chofer/#{token}/datos"
    expect(response).to have_http_status(:not_found)
  end

  it 'el vendedor no arma repartos y con la capacidad apagada no se usa nada' do
    post "#{api}/delivery_runs", params: { quote_ids: [1] }, headers: seller.create_new_auth_token, as: :json
    expect(response).to have_http_status(:forbidden)
    account.update!(custom_attributes: { 'kontrolya' => { 'capabilities' => { 'route_sales' => false } } })
    day_for(seller)
    expect(response).to have_http_status(:forbidden)
  end
end
