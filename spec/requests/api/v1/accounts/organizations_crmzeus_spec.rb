# frozen_string_literal: true

require 'rails_helper'

# CrmZeus E2 — «Convertir a cliente» con la integración Kontrolya CRM Administrativo activa.
RSpec.describe 'Organizations API con CRMZeus' do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:organization) { account.organizations.create!(name: 'Ferretería Sol') }
  let(:url) { "/api/v1/accounts/#{account.id}/organizations/#{organization.id}/change_stage" }
  let(:api) { 'http://crmzeus.test:3000/apiCrm/externalAccess/accessToken/api' }
  let(:created) { { error: false, CLIENTE_ID: 55, CLAVE: 'C-55', CLAVE_CLIENTE_ID: 56, DIR_CLI_ID: 57 }.to_json }

  before do
    create(:integrations_hook, account: account, app_id: 'crmzeus',
                               settings: { api_url_base: 'http://crmzeus.test:3000', api_access_token: 'tok', webhook: 'http://x', webhook_id: 1 })
    stub_request(:post, %r{#{api}/v1/catalog/}).to_return(status: 200, body: [].to_json)
    stub_location
    country = CrmCountry.create!(account: account, name: 'México')
    city = CrmCity.create!(account: account, state: CrmState.create!(account: account, country: country, name: 'Colima'), name: 'Colima')
    organization.addresses.create!(account: account, consignee_name: 'Principal', is_primary: true, street: 'Av. Juárez', city: city)
  end

  def stub_location
    { 'Pais' => { PAIS_ID: 1, NOMBRE: 'MEXICO' }, 'Estado' => { ESTADO_ID: 6, NOMBRE: 'COLIMA' }, 'Ciudad' => { CIUDAD_ID: 60, NOMBRE: 'COLIMA' } }
      .each { |name, row| stub_request(:post, "#{api}/v1/catalog/getLst_#{name}").to_return(status: 200, body: [row].to_json) }
  end

  it 'da de alta en CRMZeus, convierte y deja la liga en la ficha y en la bitácora' do
    stub_request(:post, "#{api}/v2/org/upd_Organizacion").to_return(status: 200, body: created)

    post url, params: { stage: 'customer' }, headers: admin.create_new_auth_token, as: :json

    expect(response).to have_http_status(:ok)
    org = response.parsed_body['organization']
    expect(org).to include('stage' => 'customer')
    expect(org['crmzeus']).to include('crmzeus_id' => 55)
    expect(org['key']).to eq('C-55')
    expect(org['events'].first['data']).to include('to' => 'customer', 'crmzeus_id' => 55)
  end

  it 'si CRMZeus rechaza, no convierte y muestra su mensaje' do
    stub_request(:post, "#{api}/v2/org/upd_Organizacion")
      .to_return(status: 422, body: { error: true, message: 'Ya está dado de alta otro cliente con la misma Clave' }.to_json)

    post url, params: { stage: 'customer' }, headers: admin.create_new_auth_token, as: :json

    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.parsed_body['error']).to include('Kontrolya CRM Administrativo', 'misma Clave')
    expect(organization.reload).to be_prospect
  end

  it 'manda las notas de catálogos sin coincidencia' do
    organization.update!(industry_name: 'Ferretería')
    stub_request(:post, "#{api}/v1/catalog/getLst_Giro").to_return(status: 200, body: [{ GIRO_ID: 1, NOMBRE: 'OTROS', ES_DEFAULT: 'S' }].to_json)
    stub_request(:post, "#{api}/v2/org/upd_Organizacion").to_return(status: 200, body: created)

    post url, params: { stage: 'customer' }, headers: admin.create_new_auth_token, as: :json

    expect(response.parsed_body['crmzeus_notes']).to eq(['Giro «Ferretería» no existe en CRMZeus: se mandó «OTROS»'])
  end

  it 'sin calle no llama a CRMZeus, no convierte y dice qué falta' do
    organization.addresses.first.update!(street: nil)

    post url, params: { stage: 'customer' }, headers: admin.create_new_auth_token, as: :json

    expect(response).to have_http_status(:unprocessable_entity)
    missing = I18n.t('organizations.errors.crmzeus_missing_street')
    expect(response.parsed_body['error']).to eq(I18n.t('organizations.errors.crmzeus_address', missing: missing))
    expect(a_request(:post, "#{api}/v2/org/upd_Organizacion")).not_to have_been_made
    expect(organization.reload).to be_prospect
  end

  # 2026-12-19: el prospecto ligado se convierte allá con el mismo CLIENTE_ID (CONVERT).
  it 'convierte el prospecto ligado en CRMZeus con CONVERT y conserva su CLIENTE_ID' do
    organization.update!(crmzeus_id: 55)
    stub = stub_request(:post, "#{api}/v2/org/upd_Organizacion")
           .with(body: hash_including('TIPO_ORG' => 2, 'CONVERT' => true, 'CLIENTE_ID' => 55))
           .to_return(status: 200, body: created)

    post url, params: { stage: 'customer' }, headers: admin.create_new_auth_token, as: :json

    expect(stub).to have_been_requested
    expect(response).to have_http_status(:ok)
    expect(organization.reload).to have_attributes(stage: 'customer', crmzeus_id: 55, crmzeus_key_id: 56, crmzeus_address_id: 57)
  end

  it 'no deja regresar a prospecto un cliente ligado' do
    organization.update!(stage: :customer, crmzeus_id: 55)

    post url, params: { stage: 'prospect' }, headers: admin.create_new_auth_token, as: :json

    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.parsed_body['error']).to eq(I18n.t('organizations.errors.crmzeus_linked'))
    expect(organization.reload).to be_customer
  end
end
