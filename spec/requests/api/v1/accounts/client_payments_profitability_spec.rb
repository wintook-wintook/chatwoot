# frozen_string_literal: true

require 'rails_helper'

# Plan-Organizador-Sectores F2 — Pagos del cliente (C-PAGO-CLI, con el portal /cliente) y Rentabilidad (C-RENTAB).
RSpec.describe 'Client payments and profitability API' do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:organization) { Organization.create!(account: account, name: 'Abarrotes Luna') }
  let!(:contact) { create(:contact, account: account, name: 'Rosa Luna', organization_id: organization.id) }
  let(:base) { "/api/v1/accounts/#{account.id}" }
  let(:headers) { admin.create_new_auth_token }

  it 'sin la capacidad no deja entrar' do
    capability_off(:client_payments)
    capability_off(:profitability)
    get "#{base}/client_payments", headers: headers, as: :json
    expect(response).to have_http_status(:forbidden)
    get "#{base}/profitability", headers: headers, as: :json
    expect(response).to have_http_status(:forbidden)
  end

  it 'registra el pago, el cliente sube su comprobante en su portal y se confirma' do
    post "#{base}/client_payments", params: { concept: 'Impuestos de noviembre', amount: '5320', due_on: '2026-12-17',
                                              organization_id: organization.id, note: 'Línea 0123',
                                              attachment: fixture_file_upload(Rails.root.join('spec/assets/attachment.pdf'), 'application/pdf') },
                                    headers: headers
    expect(response).to have_http_status(:ok)
    id = response.parsed_body.dig('payment', 'id')
    expect(response.parsed_body.dig('payment', 'attachment', 'name')).to eq('attachment.pdf')

    link = ClientPortalLink.for!(account: account, organization: organization)
    get "/cliente/#{link.token}"
    expect(response.body).to include('Impuestos de noviembre', "/pagos/#{id}")
    post "/cliente/#{link.token}/quien", params: { contact_id: contact.id }
    post "/cliente/#{link.token}/pagos/#{id}", params: { file: fixture_file_upload(Rails.root.join('spec/assets/avatar.png'), 'image/png') }
    expect(ClientPayment.find(id).status).to eq('reported')

    get "#{base}/client_payments", params: { status: 'reported', organization_id: organization.id }, headers: headers
    expect([response.parsed_body['payments'].pluck('id'), response.parsed_body.dig('counts', 'reported')]).to eq([[id], 1])

    post "#{base}/client_payments/#{id}/return", params: { reason: 'No se lee' }, headers: headers, as: :json
    expect(response.parsed_body.dig('payment', 'status')).to eq('pending')
    post "#{base}/client_payments/#{id}/confirm", headers: headers, as: :json
    expect(response.parsed_body.dig('payment', 'status')).to eq('confirmed')
  end

  it 'rentabilidad: el Administrador cambia el costo por hora' do
    patch "#{base}/profitability/settings", params: { hourly_cost: '350' }, headers: headers, as: :json
    expect(response.parsed_body['hourly_cost']).to eq(350.0)
    get "#{base}/profitability", params: { from: '2026-11' }, headers: headers, as: :json
    expect(response.parsed_body).to include('hourly_cost' => 350.0, 'can_edit_cost' => true, 'months' => 1)
  end
end
