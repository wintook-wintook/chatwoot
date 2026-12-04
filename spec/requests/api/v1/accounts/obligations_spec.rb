# frozen_string_literal: true

require 'rails_helper'

# Plan-Organizador-Sectores F2 — API de obligaciones y documentos del cliente.
RSpec.describe 'Obligations API' do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:organization) { Organization.create!(account: account, name: 'Abarrotes Luna') }
  let(:url) { "/api/v1/accounts/#{account.id}/obligations" }
  let(:auth) { admin.create_new_auth_token }

  it 'agrega presets, asigna en bloque, arma el tablero y marca hecha' do
    post "#{url}/presets", params: { keys: %w[isr_iva imss] }, headers: auth, as: :json
    types = response.parsed_body['types']
    expect(types.pluck('name')).to include('Declaración mensual ISR e IVA', 'Cuotas IMSS')

    post "#{url}/assignments", params: { obligation_type_ids: types.pluck('id'), organization_ids: [organization.id], user_id: agent.id },
                               headers: auth, as: :json
    expect(response.parsed_body['assignments'].size).to eq(2)
    post "#{url}/assignments", params: { obligation_type_ids: types.pluck('id'), organization_ids: [organization.id] }, headers: auth, as: :json
    expect(ObligationAssignment.where(account: account).count).to eq(2)

    get "#{url}/board", params: { period: '2026-12' }, headers: auth
    client = response.parsed_body['clients'].sole
    expect(client['name']).to eq('Abarrotes Luna')
    cell = client['cells'].values.first

    patch "#{url}/#{cell['id']}", params: { status: 'not_applicable' }, headers: auth, as: :json
    expect(response.parsed_body['cell']['state']).to eq('not_applicable')
  end

  it 'el agente no cambia el catálogo y sin la capacidad no hay acceso' do
    post "#{url}/types", params: { name: 'X', frequency: 'monthly', due_day: 10 }, headers: agent.create_new_auth_token, as: :json
    expect(response).to have_http_status(:unauthorized).or have_http_status(:forbidden)

    account.update!(custom_attributes: { 'kontrolya' => { 'capabilities' => { 'obligations' => false, 'client_documents' => false } } })
    get "#{url}/types", headers: auth
    expect(response).to have_http_status(:unauthorized).or have_http_status(:forbidden)
    get "/api/v1/accounts/#{account.id}/document_requests/status", headers: auth
    expect(response).to have_http_status(:unauthorized).or have_http_status(:forbidden)
  end

  it 'documentos del cliente: alta y qué falta del mes' do
    create(:contact, account: account, organization: organization)
    post "/api/v1/accounts/#{account.id}/document_requests", params: { organization_id: organization.id, name: 'Facturas de gastos', day: 5 },
                                                             headers: auth, as: :json
    expect(response.parsed_body['request']).to include('client' => 'Abarrotes Luna', 'frequency' => 'monthly')
    get "/api/v1/accounts/#{account.id}/document_requests/status", params: { period: '2026-12' }, headers: auth
    expect(response.parsed_body['clients'].sole['docs'].sole).to include('name' => 'Facturas de gastos', 'state' => 'missing')
  end
end
