# frozen_string_literal: true

require 'rails_helper'

# Plan-Servicio-Taller-Equipos — de punta a punta: activar el taller, recibir un equipo, cotizar y autorizar por
# partes, esperar la refacción, entregar con garantía y que el equipo regrese en garantía.
# rubocop:disable RSpec/MultipleExpectations -- cada ejemplo sigue un flujo de punta a punta
RSpec.describe 'Workshop API' do
  let(:account) { create(:account) }
  let(:admin)   { create(:user, account: account, role: :administrator) }
  let(:headers) { admin.create_new_auth_token }
  let(:api)     { "/api/v1/accounts/#{account.id}" }
  let(:contact) { create(:contact, account: account, name: 'Mario Duarte', phone_number: '+5215512345678') }
  let(:conversation) { create(:conversation, account: account, contact: contact, inbox: create(:inbox, account: account)) }

  before do
    account.update!(locale: 'es')
    account.enable_features!('case_work_order')
    post "#{api}/equipment_types/setup", headers: headers, as: :json
    post "#{api}/equipment_types", params: { preset: 'vehicle' }, headers: headers, as: :json
  end

  def vehicle = EquipmentType.find_by(account_id: account.id, preset: 'vehicle')

  def receive_equipment(extra = {})
    post "#{api}/workshop_receptions", headers: headers, as: :json, params: {
      contact_id: contact.id, asset: { equipment_type_id: vehicle.id, identifier: 'abc-123', brand: 'Nissan', model: 'Versa' },
      meter_value: 45_000, answers: { fuel: '1/2', damage: 'rayón puerta' }, reported_fault: 'Ruido al frenar',
      promised_at: 2.days.from_now.iso8601, signature: 'data:image/png;base64,AAAA', signed_by: 'Mario'
    }.deep_merge(extra)
    response.parsed_body
  end

  it 'activar el taller deja el tipo de caso con sus etapas y la mano de obra; la plantilla se agrega aparte (sin duplicar)' do
    type = Workshop::Setup.case_type_for(account)
    expect(type.case_type_columns.ordered.pluck(:label).first(3)).to eq(['Recibido', 'En diagnóstico', 'Esperando autorización'])
    expect(account.catalog_items.where(name: 'Mano de obra (hora)').count).to eq(1)
    post "#{api}/equipment_types/setup", headers: headers, as: :json
    post "#{api}/equipment_types", params: { preset: 'vehicle' }, headers: headers, as: :json
    get "#{api}/equipment_types", headers: headers
    expect(response.parsed_body['equipment_types'].pluck('name')).to eq(['Vehículo'])
    expect(response.parsed_body['workshop']['name']).to eq('Servicio en taller')
  end

  it 'recibe el equipo: orden con fecha promesa, lectura, hoja firmada y aviso; se encuentra por su identificador' do
    conversation
    data = receive_equipment
    order = CaseTicket.find(data['case_ticket_id'])
    expect(order).to be_workshop
    expect(order.customer_asset).to have_attributes(identifier: 'abc-123', identifier_key: 'ABC123', meter_value: 45_000)
    expect(order.due_at).to be_present
    expect(order.equipment_reception).to have_attributes(signed_by: 'Mario', reported_fault: 'Ruido al frenar')
    expect(conversation.messages.last.content).to include('vehículo abc-123', order.folio)

    get "#{api}/customer_assets/lookup", params: { identifier: 'ABC 123' }, headers: headers
    expect(response.parsed_body['customer_asset']).to include('contact_name' => 'Mario Duarte', 'meter_value' => 45_000.0)

    get "/servicio/#{order.ensure_report_token!}"
    expect(response.body).to include('Recibido', 'Ruido al frenar', 'Gasolina')

    get "#{api}/case_tickets/#{order.id}/workshop", headers: headers
    panel = response.parsed_body
    expect(panel['reception']['sheet'].find { |i| i['key'] == 'fuel' }['answer']).to eq('1/2')
    expect(panel['words']['identifier']).to eq('Placas')
  end

  it 'Servicio › Equipos busca por placas o cliente y el menú sabe que el taller está activo' do
    order = CaseTicket.find(receive_equipment['case_ticket_id'])
    get "#{api}/customer_assets/list", params: { q: 'ABC123' }, headers: headers
    row = response.parsed_body['customer_assets'].sole
    expect(row).to include('contact_name' => 'Mario Duarte', 'identifier' => 'abc-123')
    expect(row['open_order']).to include('folio' => order.folio, 'stage' => 'Recibido')
    get "#{api}/customer_assets/list", params: { q: 'mario' }, headers: headers
    expect(response.parsed_body['total']).to eq(1)

    get "#{api}/case_setting", headers: headers
    expect(response.parsed_body['workshop_active']).to be(true)
  end

  it 'pide lo obligatorio de la hoja y avisa si la lectura es menor que la anterior' do
    expect(receive_equipment(answers: { fuel: '' })['error']).to include('Gasolina')
    receive_equipment
    expect(receive_equipment(meter_value: 40_000)['warnings'].first['lower_reading']).to include('40000')
  end

  it 'sin plantillas no se puede recibir; un equipo nuevo o registrado sin tipo pide elegirlo' do
    expect(receive_equipment(asset: { equipment_type_id: nil })['error']).to eq('Elige el tipo de equipo.')
    old = account.customer_assets.create!(contact: contact, name: 'Versa', identifier: 'XYZ-9')
    expect(receive_equipment(asset: { identifier: 'XYZ-9', equipment_type_id: nil })['error']).to eq('Elige el tipo de equipo.')
    expect(receive_equipment(asset: { identifier: 'XYZ-9' })['case_ticket_id']).to be_present
    expect(old.reload.equipment_type).to eq(vehicle)

    vehicle.update!(active: false)
    expect(receive_equipment['error']).to include('Taller tipos equipo')
  end

  it 'el cliente reporta los km desde su portal' do
    order = CaseTicket.find(receive_equipment['case_ticket_id'])
    link = ClientPortalLink.for!(account: account, contact: contact)
    get "/cliente/#{link.token}"
    expect(response.body).to include('abc-123')
    post "/cliente/#{link.token}/lectura/#{order.customer_asset_id}", params: { value: '46,500' }
    expect(order.customer_asset.reload.meter_value).to eq(46_500)
    expect(EquipmentReading.last.source).to eq('portal')
  end

  it 'cotiza, se autoriza por partes, espera la refacción y sigue sola; al entregar deja garantía' do
    conversation
    order = CaseTicket.find(receive_equipment['case_ticket_id'])
    quote = Quotes::Builder.new(account, admin).create!({ contact_id: contact.id, origin_ticket_id: order.id })
    balatas = quote.items.create!(account: account, description: 'Balatas', quantity: 1, unit_price: 800)
    quote.items.create!(account: account, description: 'Lavado', quantity: 1, unit_price: 150)
    post "#{api}/case_tickets/#{order.id}/part_orders", headers: headers, as: :json,
                                                        params: { part_order: { description: 'Balatas', supplier: 'Refaccionaria', unit_cost: 500 } }

    Quotes::StatusService.new(quote, actor: admin).apply!('sent')
    expect(order.reload.status).to eq('waiting_on_customer')
    expect(order.case_type_column.label).to eq('Esperando autorización')

    post "/cotizacion/#{quote.public_token}/aceptar", params: { accepted_by_name: 'Mario', item_ids: [balatas.id] }
    expect(order.reload.work_order_items.pluck(:description)).to eq(['Balatas'])
    expect(order.case_type_column.label).to eq('Esperando refacción')

    part = order.part_orders.first
    patch "#{api}/case_tickets/#{order.id}/part_orders/#{part.id}", params: { part_order: { status: 'arrived' } }, headers: headers, as: :json
    expect(order.reload.case_type_column.label).to eq('En reparación')
    expect(response.parsed_body['margin']).to include('charged' => 800.0, 'cost' => 500.0, 'margin' => 300.0)

    Workshop::Flow.move!(order, 'resolved', reason: 'Listo')
    expect(conversation.messages.last.content).to include('listo para entregar')
    order.reload.transition!('closed', closure: { actual_hours: 2, received_by: 'Mario' }, force: true)
    expect(order.reload.warranty).to include('months' => 3)

    expect(receive_equipment['warnings'].first).to include('warranty_of' => order.folio)
  end
end
# rubocop:enable RSpec/MultipleExpectations
