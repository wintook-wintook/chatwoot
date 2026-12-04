# frozen_string_literal: true

require 'rails_helper'

# Ventas › Control de viáticos: el vendedor registra lo suyo; el capturista a nombre de cualquiera (también choferes
# que no son usuarios); quien aprueba aprueba o rechaza (con motivo), reembolsa y da anticipos que se comprueban.
RSpec.describe 'Control de viáticos' do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator, name: 'Ana Dueña') }
  let(:seller) { create(:user, account: account, role: :agent, name: 'Luis Ventas') }
  let(:own) { account.organizations.create!(name: 'Mi empresa', internal_use: true) }
  let(:driver) { create(:contact, account: account, name: 'Pedro Chofer', organization: own) }
  let(:base) { "/api/v1/accounts/#{account.id}/travel_expenses" }

  before do
    seller_role = AccessRole.for_account(account).find { |r| r.key == 'seller' }
    account.account_users.find_by(user: seller).update!(access_role: seller_role)
  end

  def post_expense(user, params)
    post base, params: { spent_on: '2026-12-02', category: 'fuel', amount: 800 }.merge(params), headers: user.create_new_auth_token
    response
  end

  it 'el vendedor registra lo suyo con su ticket y solo ve lo suyo; no registra a nombre de otros' do
    res = post_expense(seller, receipt: fixture_file_upload(Rails.root.join('spec/assets/attachment.pdf'), 'application/pdf'))
    expect(res).to have_http_status(:ok)
    expect(res.parsed_body['expense']).to include('person' => 'Luis Ventas', 'status' => 'pending')
    expect(res.parsed_body['expense']['receipt_url']).to be_present

    expect(post_expense(seller, contact_id: driver.id)).to have_http_status(:forbidden)
    post_expense(admin, contact_id: driver.id)
    get base, headers: seller.create_new_auth_token
    expect(response.parsed_body['expenses'].pluck('person')).to eq(['Luis Ventas'])
  end

  it 'el capturista registra al chofer; quien aprueba rechaza con motivo, aprueba y reembolsa' do
    first = post_expense(admin, contact_id: driver.id, category: 'tolls', amount: 250).parsed_body['expense']['id']
    second = post_expense(admin, contact_id: driver.id, amount: 900).parsed_body['expense']['id']

    post "#{base}/review", params: { ids: [first], decision: 'reject' }, headers: admin.create_new_auth_token
    expect(response).to have_http_status(:unprocessable_entity)
    post "#{base}/review", params: { ids: [first], decision: 'reject', reason: 'Sin ticket legible' }, headers: admin.create_new_auth_token
    post "#{base}/review", params: { ids: [second], decision: 'approve' }, headers: admin.create_new_auth_token
    get "#{base}/balances", headers: admin.create_new_auth_token
    expect(response.parsed_body['to_reimburse'].sole).to include('person' => 'Pedro Chofer', 'to_reimburse' => 900.0)

    post "#{base}/reimburse", params: { contact_id: driver.id }, headers: admin.create_new_auth_token
    expect(TravelExpense.find(second).status).to eq('reimbursed')
    expect(TravelExpense.find(first)).to have_attributes(status: 'rejected', reject_reason: 'Sin ticket legible')
  end

  it 'anticipo: los gastos de sus fechas se descuentan y al cerrar queda el saldo' do
    post "#{base}/advances", params: { user_id: seller.id, amount: 3000, purpose: 'Viaje a Monterrey',
                                       starts_on: '2026-12-01', ends_on: '2026-12-03' }, headers: admin.create_new_auth_token
    advance_id = response.parsed_body.dig('advance', 'id')
    id = post_expense(seller, amount: 1200).parsed_body['expense']['id']
    expect(TravelExpense.find(id).travel_advance_id).to eq(advance_id)
    post "#{base}/review", params: { ids: [id], decision: 'approve' }, headers: admin.create_new_auth_token

    get "#{base}/balances", headers: admin.create_new_auth_token
    expect(response.parsed_body['advances'].sole).to include('spent' => 1200.0, 'balance' => 1800.0)
    expect(response.parsed_body['to_reimburse']).to be_empty
    post "#{base}/advances/#{advance_id}/settle", headers: admin.create_new_auth_token
    expect(TravelExpense.find(id).status).to eq('reimbursed')
    expect(TravelAdvance.find(advance_id).status).to eq('settled')
  end

  it 'el vendedor no aprueba ni ve saldos; el reporte suma por persona y tipo' do
    id = post_expense(seller, {}).parsed_body['expense']['id']
    post "#{base}/review", params: { ids: [id], decision: 'approve' }, headers: seller.create_new_auth_token
    expect(response).to have_http_status(:forbidden)

    get "#{base}/report", params: { from: '2026-12-01', to: '2026-12-31' }, headers: admin.create_new_auth_token
    expect(response.parsed_body).to include('total' => 800.0, 'by_category' => { 'fuel' => 800.0 })
    expect(response.parsed_body['by_person'].sole).to include('person' => 'Luis Ventas', 'spent' => 800.0)
  end

  it 'con «Control de viáticos» apagada no se puede usar' do
    account.update!(custom_attributes: { 'kontrolya' => { 'capabilities' => { 'travel_expenses' => false } } })
    get base, headers: admin.create_new_auth_token
    expect(response).to have_http_status(:forbidden)
  end

  it 'el gasto va al camión de tu empresa (no de otra cuenta) y el reporte cuenta los pedidos de ruta como vendido' do
    truck = CustomerAsset.create!(account: account, contact: driver, organization: own, name: 'Camión 3')
    stranger = create(:account)
    other = CustomerAsset.create!(account: stranger, contact: create(:contact, account: stranger), name: 'Ajeno')
    expect(post_expense(admin, contact_id: driver.id, customer_asset_id: other.id)).to have_http_status(:unprocessable_entity)
    expect(post_expense(admin, contact_id: driver.id, customer_asset_id: truck.id)).to have_http_status(:ok)

    get "#{base}/people", headers: admin.create_new_auth_token
    expect(response.parsed_body['vehicles'].pluck('id')).to eq([truck.id])

    water = account.catalog_items.create!(name: 'Agua', kind: :product, price: 500, active: true)
    post_expense(seller, {})
    RouteSales::Orders.create!(account, seller, create(:contact, account: account), [{ 'catalog_item_id' => water.id, 'quantity' => 1 }])
    get "#{base}/report", params: { from: '2026-01-01', to: '2099-12-31' }, headers: admin.create_new_auth_token
    row = response.parsed_body['by_person'].find { |r| r['user_id'] == seller.id }
    expect(row['won']).to be > 0
    expect(response.parsed_body['by_asset'].sole['spent']).to eq(800.0)
  end
end
