# frozen_string_literal: true

require 'rails_helper'

# CrmZeus E3 — mandar el cliente a Kontrolya CRM Administrativo después de guardarlo (y «Reintentar»).
RSpec.describe 'Organization CRMZeus sync API' do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:organization) do
    account.organizations.create!(name: 'Cliente editado', stage: :customer, key: 'CLI248',
                                  crmzeus_id: 15_883, crmzeus_key_id: 15_885, crmzeus_address_id: 15_884)
  end
  let(:url) { "/api/v1/accounts/#{account.id}/organizations/#{organization.id}/crmzeus_sync" }
  let(:api) { 'http://crmzeus.test:3000/apiCrm/externalAccess/accessToken/api' }
  let(:hook_settings) { { api_url_base: 'http://crmzeus.test:3000', api_access_token: 'tok', webhook: 'http://x', webhook_id: 1 } }

  before do
    create(:integrations_hook, account: account, app_id: 'crmzeus', settings: hook_settings)
    stub_request(:post, %r{#{api}/v1/catalog/}).to_return(status: 200, body: [].to_json)
  end

  it 'actualiza el cliente ligado con su nombre nuevo' do
    stub = stub_request(:post, "#{api}/v2/org/upd_Organizacion")
           .with(body: hash_including('CLIENTE_ID' => 15_883, 'CLAVE_CLIENTE_ID' => 15_885, 'DIR_CLI_ID' => 15_884,
                                      'NOMBRE_COMERCIAL' => 'Cliente editado'))
           .to_return(status: 200, body: { error: false, CLIENTE_ID: 15_883, CLAVE: 'CLI248', CLAVE_CLIENTE_ID: 15_885,
                                           DIR_CLI_ID: 15_884 }.to_json)

    post url, headers: admin.create_new_auth_token, as: :json

    expect(stub).to have_been_requested
    expect(response.parsed_body).to include('synced' => true, 'key' => 'CLI248')
    expect(response.parsed_body['crmzeus']).to include('crmzeus_id' => 15_883, 'crmzeus_error' => nil)
  end

  # 2026-12-17: lo borrado en Wintook va en null (CRMZeus lo borra); los obligatorios de CRMZeus vacíos no se mandan.
  it 'en actualización borra los catálogos opcionales vacíos y no manda vacíos los obligatorios' do
    stub = stub_request(:post, "#{api}/v2/org/upd_Organizacion")
           .with do |request|
             body = JSON.parse(request.body)
             body.key?('GIRO_ID') && body['GIRO_ID'].nil? && !body.key?('TIPO_CLIENTE_ID') && !body.key?('MONEDA_ID')
           end
           .to_return(status: 200, body: { error: false, CLIENTE_ID: 15_883 }.to_json)

    post url, headers: admin.create_new_auth_token, as: :json

    expect(stub).to have_been_requested
  end

  it 'si CRMZeus rechaza: 422 con su mensaje y crmzeus_error (lo de Wintook ya quedó)' do
    stub_request(:post, "#{api}/v2/org/upd_Organizacion")
      .to_return(status: 422, body: { error: true, message: 'Ya está dado de alta otro cliente o prospecto con la misma razón social' }.to_json)

    post url, headers: admin.create_new_auth_token, as: :json

    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.parsed_body['error']).to include('Kontrolya CRM Administrativo', 'misma razón social')
    expect(response.parsed_body['crmzeus']['crmzeus_error']).to include('misma razón social')
  end

  # 2026-12-19: el prospecto también se manda, como prospecto.
  it 'un prospecto se manda como prospecto (TIPO_ORG 2)' do
    prospect = account.organizations.create!(name: 'Prospecto')
    stub = stub_request(:post, "#{api}/v2/org/upd_Organizacion")
           .with(body: hash_including('TIPO_ORG' => 2, 'NOMBRE_COMERCIAL' => 'Prospecto'))
           .to_return(status: 200, body: { error: false, CLIENTE_ID: 500_001 }.to_json)

    post "/api/v1/accounts/#{account.id}/organizations/#{prospect.id}/crmzeus_sync", headers: admin.create_new_auth_token, as: :json

    expect(stub).to have_been_requested
    expect(response.parsed_body).to include('synced' => true)
    expect(prospect.reload.crmzeus_id).to eq(500_001)
  end

  it 'alta sin domicilio: no llama a CRMZeus y dice que se guardó pero no se mandó' do
    unlinked = account.organizations.create!(name: 'Sin domicilio', stage: :customer)

    post "/api/v1/accounts/#{account.id}/organizations/#{unlinked.id}/crmzeus_sync", headers: admin.create_new_auth_token, as: :json

    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.parsed_body['error']).to start_with(I18n.t('organizations.errors.crmzeus_save_not_sent', message: ''))
    expect(a_request(:post, "#{api}/v2/org/upd_Organizacion")).not_to have_been_made
    expect(unlinked.reload.crmzeus_error).to include(I18n.t('organizations.errors.crmzeus_missing_street'))
  end
end
