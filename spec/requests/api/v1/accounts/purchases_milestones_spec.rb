# frozen_string_literal: true

require 'rails_helper'

# Plan-Organizador-Sectores F1.4 (pedidos al proveedor de una venta) y F1.6 (cobro por hitos): endpoints y capacidad.
RSpec.describe 'Purchases and quote milestones API' do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:contact) { create(:contact, account: account) }
  let(:type) { CaseType.create!(account: account, name: 'Venta', color: '#8b5cf6', case_class: :commercial) }
  let(:opportunity) do
    CaseTicket.create!(account: account, case_type: type, contact: contact, assignee: admin, title: 'Equipo',
                       description: 'Equipo', priority: :medium)
  end
  let(:quote) do
    q = Quotes::Builder.new(account, admin).create!({ contact_id: contact.id, opportunity_id: opportunity.id }, create_opportunity: false)
    q.items.create!(account_id: account.id, description: 'Servidor', quantity: 1, unit_price: 50_000, position: 0, discount_percent: 0)
    q.recalculate!
    q
  end
  let(:headers) { admin.create_new_auth_token }

  it 'pedidos al proveedor: alta, llegó y apagado con la capacidad' do
    base = "/api/v1/accounts/#{account.id}/case_tickets/#{opportunity.id}/purchase_orders"
    post base, params: { purchase_order: { description: 'Servidor HP', quantity: 1, unit_cost: 38_000, supplier: 'CT' } },
               headers: headers, as: :json
    expect(response).to have_http_status(:created)
    id = response.parsed_body['parts'].sole['id']

    patch "#{base}/#{id}", params: { purchase_order: { status: 'arrived' } }, headers: headers, as: :json
    expect(response.parsed_body['parts'].sole).to include('status' => 'arrived')
    expect(response.parsed_body['parts'].sole['delivery_task']).to be_present

    capability_off(:purchases)
    get base, headers: headers, as: :json
    expect(response).to have_http_status(:forbidden)
  end

  it 'hitos: plantilla, cobrar ahora y pagado' do
    base = "/api/v1/accounts/#{account.id}/quotes/#{quote.id}/milestones"
    put base, params: { template: 'half' }, headers: headers, as: :json
    expect(response.parsed_body['milestones'].pluck('amount')).to eq([25_000.0, 25_000.0])

    id = response.parsed_body['milestones'].last['id']
    post "#{base}/#{id}/due", headers: headers, as: :json
    expect(response).to have_http_status(:unprocessable_entity)

    quote.update!(status: :won)
    post "#{base}/#{id}/due", headers: headers, as: :json
    expect(response.parsed_body['milestones'].last['status']).to eq('due')
    post "#{base}/#{id}/pay", headers: headers, as: :json
    expect(response.parsed_body['milestones'].last['status']).to eq('paid')

    get "/cotizacion/#{quote.public_token}"
    expect(response.body).to include('data-test="public-milestones"')
  end
end
