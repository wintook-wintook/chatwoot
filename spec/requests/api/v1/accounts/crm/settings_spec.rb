# frozen_string_literal: true

require 'rails_helper'

# CrmZeus Q3.1 — parámetros de CrmZeus de la cuenta.
RSpec.describe 'CrmZeus Settings API' do
  let(:account) { create(:account, locale: 'es') }
  let(:admin)   { create(:user, account: account, role: :administrator) }
  let(:agent)   { create(:user, account: account, role: :agent) }
  let(:url) { "/api/v1/accounts/#{account.id}/crm/settings" }

  it 'sin renglón devuelve los de omisión y no lo crea' do
    get url, headers: agent.create_new_auth_token, as: :json

    expect(response).to have_http_status(:ok)
    defaults = { 'require_delivery_date' => false, 'show_article_notes' => true, 'show_kit_components' => false,
                 'external_db_connection_id' => nil, 'erp_connection' => nil, 'erp_fingerprint' => nil, 'erp_linked_count' => 0 }
    expect(response.parsed_body['settings']).to eq(defaults)
    expect(CrmSetting.where(account: account)).not_to exist
  end

  it 'el Administrador los cambia y los catálogos los traen' do
    patch url, params: { settings: { require_delivery_date: true, show_article_notes: false, show_kit_components: true } },
               headers: admin.create_new_auth_token, as: :json

    expected = { 'require_delivery_date' => true, 'show_article_notes' => false, 'show_kit_components' => true,
                 'external_db_connection_id' => nil, 'erp_connection' => nil, 'erp_fingerprint' => nil, 'erp_linked_count' => 0 }
    expect(response.parsed_body['settings']).to eq(expected)
    get "/api/v1/accounts/#{account.id}/crm/catalogs", headers: agent.create_new_auth_token, as: :json
    expect(response.parsed_body['settings']).to eq(expected)
  end

  # S0 — de qué «Conexión ERP» sincroniza CrmZeus.
  describe 'conexión ERP' do
    def connection(name, erp_type, owner = account)
      ExternalDbConnection.create!(account: owner, name: name, engine: :mssql, erp_type: erp_type, host: 'erp.test', port: 1433,
                                   database: 'adEmpresa')
    end

    it 'ofrece solo las de Contpaq, MyBusiness, Microsip y SAE de la cuenta, sin credenciales, y guarda la elegida' do
      contpaq = connection('Contpaq Matriz', :contpaq)
      connection('Genérica', :generic)
      connection('MyBusiness', :mybusiness)
      connection('De otra cuenta', :contpaq, create(:account))

      get url, headers: admin.create_new_auth_token, as: :json
      expect(response.parsed_body['erp_connections'].pluck('name')).to eq(['Contpaq Matriz', 'MyBusiness'])
      expect(response.parsed_body['erp_connections'].first.keys).to contain_exactly('id', 'name', 'erp_type', 'engine', 'active')

      patch url, params: { settings: { external_db_connection_id: contpaq.id } }, headers: admin.create_new_auth_token, as: :json
      expect(response.parsed_body['settings']).to include('external_db_connection_id' => contpaq.id,
                                                          'erp_connection' => include('name' => 'Contpaq Matriz', 'erp_type' => 'contpaq'))

      contpaq.destroy!
      expect(CrmSetting.for_account(account).reload.external_db_connection_id).to be_nil
    end

    it 'rechaza una conexión genérica o de otra cuenta' do
      [connection('Genérica', :generic), connection('Ajena', :contpaq, create(:account))].each do |item|
        patch url, params: { settings: { external_db_connection_id: item.id } }, headers: admin.create_new_auth_token, as: :json
        expect(response).to have_http_status(:unprocessable_entity)
      end
      expect(CrmSetting.for_account(account).external_db_connection_id).to be_nil
    end
  end

  it 'un agente no los cambia' do
    patch url, params: { settings: { require_delivery_date: true } }, headers: agent.create_new_auth_token, as: :json

    expect(response).to have_http_status(:forbidden)
    expect(CrmSetting.where(account: account)).not_to exist
  end
end
