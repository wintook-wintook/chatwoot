# frozen_string_literal: true

require 'rails_helper'

# «Uso interno» (2026-12-01): las organizaciones que son la propia empresa. Con «Taller de uso interno», sus equipos
# se atienden sin avisos al cliente ni encuesta, con su costo; fuera de cobranza y de lo que atiende un agente listo.
RSpec.describe 'Uso interno' do
  let(:account) { create(:account, locale: 'es') }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:headers) { admin.create_new_auth_token }
  let(:api) { "/api/v1/accounts/#{account.id}" }
  let(:own) { account.organizations.create!(name: 'Mi empresa', internal_use: true) }
  let(:employee) { create(:contact, account: account, name: 'Luis Chofer', phone_number: '+5215511112222', organization: own) }

  before do
    account.enable_features!('case_work_order')
    post "#{api}/equipment_types/setup", headers: headers, as: :json
    post "#{api}/equipment_types", params: { preset: 'vehicle' }, headers: headers, as: :json
    create(:conversation, account: account, contact: employee, inbox: create(:inbox, account: account))
  end

  def receive_equipment(contact)
    vehicle = EquipmentType.find_by(account_id: account.id, preset: 'vehicle')
    post "#{api}/workshop_receptions", headers: headers, as: :json, params: {
      contact_id: contact.id, asset: { equipment_type_id: vehicle.id, identifier: 'GRUA-3', brand: 'Ford' },
      meter_value: 1000, answers: { fuel: '1/2', damage: 'ninguno' }, reported_fault: 'Tira aceite',
      promised_at: 2.days.from_now.iso8601, signature: 'data:image/png;base64,AAAA', signed_by: 'Luis'
    }
    raise response.body unless response.parsed_body['case_ticket_id']

    CaseTicket.find(response.parsed_body['case_ticket_id'])
  end

  it 'con «Taller de uso interno» no se le avisa al cliente ni se pide calificar, y se ve lo gastado' do
    order = receive_equipment(employee)
    expect(order.organization_id).to eq(own.id)
    expect(Workshop::Notifier.internal?(order)).to be(true)
    note = order.case_events.where("payload ->> 'field' = 'workshop_notice'").last
    expect(note.payload['result']).to eq('internal')
    expect(CaseSurvey.new(order).send(:asks_rating?)).to be(false)

    order.part_orders.create!(account: account, description: 'Empaque', quantity: 2, unit_cost: 150)
    get "#{api}/customer_assets/list", params: { owner: 'internal' }, headers: headers, as: :json
    asset = response.parsed_body['customer_assets'].sole
    expect(asset).to include('internal_use' => true)
    expect(asset['internal_cost']).to include('parts' => 300.0, 'orders' => 1)
    get "#{api}/customer_assets/list", params: { owner: 'clients' }, headers: headers, as: :json
    expect(response.parsed_body['customer_assets']).to be_empty
  end

  it 'sin la capacidad prendida se avisa como a cualquier cliente' do
    account.update!(custom_attributes: { 'kontrolya' => { 'capabilities' => { 'workshop_internal' => false } } })
    order = receive_equipment(employee)
    expect(Workshop::Notifier.internal?(order)).to be(false)
  end

  it 'lo que se debe la propia empresa no es cartera y sus empleados no los toma un agente listo' do
    customer = account.receivable_customers.create!(external_key: 'clave:INT', name: 'Mi empresa', organization: own,
                                                    link_status: 'linked')
    customer.receivables.create!(account: account, folio: 'I-1', due_on: 5.days.ago.to_date, balance: 900, total: 900)
    expect(Receivables::Overview.call(account.reload)[:totals]).to eq({})
    expect(Motor2::InboxRouter.send(:for_people?, employee.conversations.first)).to be(true)
  end
end
