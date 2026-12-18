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
                 'erp_connection' => nil, 'erp_fingerprint' => nil, 'erp_linked_count' => 0 }
    expect(response.parsed_body['settings']).to eq(defaults)
    expect(CrmSetting.where(account: account)).not_to exist
  end

  it 'el Administrador los cambia y los catálogos los traen' do
    patch url, params: { settings: { require_delivery_date: true, show_article_notes: false, show_kit_components: true } },
               headers: admin.create_new_auth_token, as: :json

    expected = { 'require_delivery_date' => true, 'show_article_notes' => false, 'show_kit_components' => true,
                 'erp_connection' => nil, 'erp_fingerprint' => nil, 'erp_linked_count' => 0 }
    expect(response.parsed_body['settings']).to eq(expected)
    get "/api/v1/accounts/#{account.id}/crm/catalogs", headers: agent.create_new_auth_token, as: :json
    expect(response.parsed_body['settings']).to eq(expected)
  end

  # S0.1 — la conexión ERP se configura en Ajustes › Integraciones › Sistema administrativo (ERP); aquí solo se muestra.
  it 'muestra la conexión de la integración, sin credenciales' do
    Crm::Sync::ErpConnection.save!(account, 'erp_type' => 'contpaq', 'engine' => 'mssql', 'host' => 'erp.test', 'port' => 1433,
                                            'database' => 'adEmpresa', 'password' => 'secreta')

    get url, headers: admin.create_new_auth_token, as: :json

    expect(response.parsed_body['settings']['erp_connection'])
      .to eq('name' => 'Sistema administrativo (ERP)', 'erp_type' => 'contpaq', 'engine' => 'mssql')
    expect(response.body).not_to include('secreta', 'erp.test')
  end

  it 'un agente no los cambia' do
    patch url, params: { settings: { require_delivery_date: true } }, headers: agent.create_new_auth_token, as: :json

    expect(response).to have_http_status(:forbidden)
    expect(CrmSetting.where(account: account)).not_to exist
  end
end
