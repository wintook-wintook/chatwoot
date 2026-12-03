# frozen_string_literal: true

require 'rails_helper'

# CrmZeus S1 — API de sincronización (el lector del ERP se sustituye: no hay ERP en las pruebas).
RSpec.describe 'CrmZeus Sync API' do
  let(:account) { create(:account, locale: 'es') }
  let(:admin)   { create(:user, account: account, role: :administrator) }
  let(:agent)   { create(:user, account: account, role: :agent) }
  let(:base)    { "/api/v1/accounts/#{account.id}/crm/sync" }
  let(:connection) do
    ExternalDbConnection.create!(account: account, name: 'Contpaq', engine: :mssql, erp_type: :contpaq, host: 'erp.test', port: 1433,
                                 database: 'adEmpresa')
  end
  let(:company) { { 'guid' => 'abc', 'rfc' => 'AAA010101AAA', 'name' => 'Panchitos Corp.' } }
  let(:reader) do
    instance_double(Crm::Sync::Readers::Contpaq, company: company, close: nil,
                                                 catalogs: [{ key: 'sellers', rows: [{ 'erp_id' => '1', 'name' => 'Laura' }] }])
  end

  before do
    Crm::DefaultCatalogs.ensure!(account)
    allow(Crm::Sync::Readers).to receive(:for).and_return(reader)
  end

  it 'un ERP que aún no se sincroniza avisa sin leer ni tocar nada' do
    allow(Crm::Sync::Readers).to receive(:for).and_call_original
    connection.update!(erp_type: :microsip, engine: :firebird)
    CrmSetting.for_account(account).update!(external_db_connection: connection)

    get "#{base}/catalogs", headers: admin.create_new_auth_token, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.parsed_body['message']).to eq('La sincronización con Microsip todavía no está disponible.')
    expect(CrmSetting.for_account(account).erp_fingerprint).to be_nil
  end

  it 'sin conexión en Parámetros avisa; solo el Administrador sincroniza' do
    get "#{base}/catalogs", headers: admin.create_new_auth_token, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.parsed_body['message']).to include('Parámetros')

    get "#{base}/catalogs", headers: agent.create_new_auth_token, as: :json
    expect(response).to have_http_status(:forbidden)
  end

  it 'trae las secciones, escribe renglón por renglón y bloquea otra empresa hasta desligar' do
    CrmSetting.for_account(account).update!(external_db_connection: connection)

    get "#{base}/catalogs", headers: admin.create_new_auth_token, as: :json
    expect(response.parsed_body).to include('sections' => [include('key' => 'sellers')], 'company' => include('name' => 'Panchitos Corp.'))

    put "#{base}/catalogs/sellers", params: { row: { erp_id: '1', name: 'Laura' } }, headers: admin.create_new_auth_token, as: :json
    expect(response.parsed_body).to eq('ok' => true)
    put "#{base}/catalogs/sellers", params: { row: { name: 'Sin id' } }, headers: admin.create_new_auth_token, as: :json
    expect(response.parsed_body).to include('ok' => false, 'error' => include('id del ERP'))

    company['guid'] = 'otra'
    get "#{base}/catalogs", headers: admin.create_new_auth_token, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.parsed_body).to include('company_mismatch' => true)

    post "#{base}/unlink", headers: admin.create_new_auth_token, as: :json
    expect(account.crm_sellers.find_by!(name: 'Laura').erp_id).to be_nil
    get "#{base}/catalogs", headers: admin.create_new_auth_token, as: :json
    expect(response).to have_http_status(:ok)
  end
end
