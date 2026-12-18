# frozen_string_literal: true

require 'rails_helper'

# CrmZeus S1 — API de sincronización (el lector del ERP se sustituye: no hay ERP en las pruebas).
RSpec.describe 'CrmZeus Sync API' do
  let(:account) { create(:account, locale: 'es') }
  let(:company) { { 'guid' => 'abc', 'rfc' => 'AAA010101AAA', 'name' => 'Panchitos Corp.' } }
  let(:reader) do
    instance_double(Crm::Sync::Readers::Contpaq, company: company, close: nil,
                                                 sellers: [{ 'erp_id' => '1', 'code' => 'V1', 'name' => 'Laura' }],
                                                 catalogs: [{ key: 'ratings', rows: [{ 'erp_id' => '1', 'name' => 'Oro' }] }])
  end
  let(:admin)   { create(:user, account: account, role: :administrator) }
  let(:agent)   { create(:user, account: account, role: :agent) }
  let(:base)    { "/api/v1/accounts/#{account.id}/crm/sync" }

  # S0.1: la conexión es la de la integración «Sistema administrativo (ERP)» (crm_settings.erp_connection).
  def connect_erp(erp_type: 'contpaq', engine: 'mssql', port: 1433)
    Crm::Sync::ErpConnection.save!(account, 'erp_type' => erp_type, 'engine' => engine, 'host' => 'erp.test', 'port' => port,
                                            'database' => 'adEmpresa', 'password' => 'secreta')
  end

  before do
    Crm::DefaultCatalogs.ensure!(account)
    allow(Crm::Sync::Readers).to receive(:for).and_return(reader)
  end

  it 'un ERP que aún no se sincroniza avisa sin leer ni tocar nada' do
    allow(Crm::Sync::Readers).to receive(:for).and_call_original
    connect_erp(erp_type: 'microsip', engine: 'firebird', port: 3050)

    get "#{base}/catalogs", headers: admin.create_new_auth_token, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.parsed_body['message']).to eq('La sincronización con Microsip todavía no está disponible.')
    expect(CrmSetting.for_account(account).erp_fingerprint).to be_nil
  end

  it 'sin conexión del ERP avisa; solo el Administrador sincroniza' do
    get "#{base}/catalogs", headers: admin.create_new_auth_token, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.parsed_body['message']).to include('Sistema administrativo (ERP)')

    get "#{base}/catalogs", headers: agent.create_new_auth_token, as: :json
    expect(response).to have_http_status(:forbidden)
  end

  it 'trae las secciones, escribe renglón por renglón y bloquea otra empresa hasta desligar' do
    connect_erp

    get "#{base}/catalogs", headers: admin.create_new_auth_token, as: :json
    expect(response.parsed_body).to include('sections' => [include('key' => 'ratings')], 'company' => include('name' => 'Panchitos Corp.'))

    put "#{base}/catalogs/ratings", params: { row: { erp_id: '1', name: 'Oro' } }, headers: admin.create_new_auth_token, as: :json
    expect(response.parsed_body).to eq('ok' => true)
    put "#{base}/catalogs/ratings", params: { row: { name: 'Sin id' } }, headers: admin.create_new_auth_token, as: :json
    expect(response.parsed_body).to include('ok' => false, 'error' => include('id del ERP'))

    company['guid'] = 'otra'
    get "#{base}/catalogs", headers: admin.create_new_auth_token, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.parsed_body).to include('company_mismatch' => true)

    post "#{base}/unlink", headers: admin.create_new_auth_token, as: :json
    expect(account.crm_lookups.rating.find_by!(name: 'Oro').erp_id).to be_nil
    get "#{base}/catalogs", headers: admin.create_new_auth_token, as: :json
    expect(response).to have_http_status(:ok)
  end

  describe 'artículos' do
    let(:headers) { admin.create_new_auth_token }
    let(:article) do
      { 'erp_id' => '10', 'code' => 'A1', 'name' => 'Mouse', 'stockable' => true, 'kit' => false, 'taxes' => [8.0],
        'prices' => [{ 'erp_id' => '1', 'name' => 'Precio de lista', 'price' => 20.5 }] }
    end

    before do
      connect_erp
      CatalogPriceLists.default_for(account).update!(erp_id: '1')
      allow(reader).to receive_messages(article_classification: { 'name' => 'Línea', 'values' => [] }, articles: [article],
                                        article_index: [{ 'erp_id' => '10', 'kit' => false }])
    end

    it 'da los filtros y los renglones, y escribe con todo lo anidado' do
      get "#{base}/articles/filters", headers: headers
      expect(response.parsed_body['classification']).to include('name' => 'Línea')
      get "#{base}/articles", params: { limit: 5 }, headers: headers
      expect(response.parsed_body['sections']).to eq([{ 'key' => 'articles', 'rows' => [article] }])

      put "#{base}/articles/articles", params: { row: article }, headers: headers, as: :json
      expect(response.parsed_body).to eq('ok' => true, 'notes' => [])
      item = account.catalog_items.find_by!(erp_id: '10')
      expect(item).to have_attributes(price: 20.5, updated_by_id: admin.id, tax_rate: have_attributes(percent: 8))
    end

    it 'un renglón incompleto da su error; el agente no entra' do
      put "#{base}/articles/articles", params: { row: article.except('code') }, headers: headers, as: :json
      expect(response.parsed_body).to include('ok' => false)
      put "#{base}/articles/articles", params: { row: article }, headers: agent.create_new_auth_token, as: :json
      expect(response).to have_http_status(:forbidden)
    end

    it 'lo que ya no está activo en el ERP viene aparte y se da de baja' do
      keyboard = account.catalog_items.create!(name: 'Teclado', sku: 'T1', price: 1, erp_id: '20', erp_synced_at: Time.current)
      get "#{base}/articles", headers: headers
      retired = response.parsed_body['sections'].last
      expect(retired).to eq('key' => 'retired_articles', 'rows' => [{ 'erp_id' => '20', 'code' => 'T1', 'name' => 'Teclado' }])
      put "#{base}/articles/retired_articles", params: { row: retired['rows'].first }, headers: headers, as: :json
      expect(response.parsed_body).to eq('ok' => true, 'notes' => ['dado de baja'])
      expect(keyboard.reload.sellable?).to be(false)
    end
  end

  describe 'clientes (S3)' do
    let(:headers) { admin.create_new_auth_token }
    let(:customer) do
      { 'erp_id' => '28', 'code' => 'C1', 'name' => 'Abarrotes Diana', 'tax_id' => 'XAXX010101000', 'credit_days' => 0,
        'addresses' => [{ 'erp_id' => '104', 'primary' => true, 'street' => 'Calle 1', 'city' => 'Colima', 'state' => 'Colima',
                          'country' => 'México' }] }
    end

    before do
      connect_erp
      account.payment_terms.create!(name: 'Contado')
      allow(reader).to receive_messages(customers: [customer], customer_index: [{ 'erp_id' => '28' }])
    end

    it 'da los renglones y escribe el cliente con su domicilio' do
      get "#{base}/customers", params: { limit: 5 }, headers: headers
      expect(response.parsed_body['sections']).to eq([{ 'key' => 'customers', 'rows' => [customer] }])

      put "#{base}/customers/customers", params: { row: customer }, headers: headers, as: :json
      expect(response.parsed_body).to eq('ok' => true, 'notes' => ['se agregó la ciudad «Colima, Colima, México»'])
      organization = account.organizations.find_by!(erp_id: '28')
      expect(organization).to have_attributes(name: 'Abarrotes Diana', tax_id: nil, stage: 'customer', updated_by_id: admin.id)
      expect(organization.addresses.sole).to have_attributes(street: 'Calle 1', erp_id: '104')
    end

    it 'lo que ya no está activo en el ERP viene aparte y queda Inactivo' do
      gone = account.organizations.create!(name: 'Se fue', key: 'X9', erp_id: '90', erp_synced_at: Time.current)

      get "#{base}/customers", headers: headers
      retired = response.parsed_body['sections'].last
      expect(retired).to eq('key' => 'retired_customers', 'rows' => [{ 'erp_id' => '90', 'code' => 'X9', 'name' => 'Se fue' }])
      put "#{base}/customers/retired_customers", params: { row: retired['rows'].first }, headers: headers, as: :json
      expect(response.parsed_body).to eq('ok' => true, 'notes' => ['dado de baja'])
      expect(gone.reload).to have_attributes(status: 'inactive', suspension_reason: 'Dado de baja en el ERP')
    end

    it 'un renglón incompleto da su error; el agente no entra' do
      put "#{base}/customers/customers", params: { row: customer.except('code') }, headers: headers, as: :json
      expect(response.parsed_body).to include('ok' => false, 'error' => 'La clave no ha sido definida.')
      get "#{base}/customers", headers: agent.create_new_auth_token
      expect(response).to have_http_status(:forbidden)
    end
  end

  describe 'vendedores' do
    let(:url) { "#{base}/sellers" }
    let(:headers) { admin.create_new_auth_token }

    before { connect_erp }

    it 'los lee con los usuarios de la cuenta y guarda la liga' do
      get url, headers: headers, as: :json
      expect(response.parsed_body).to include('sellers' => [include('erp_id' => '1', 'name' => 'Laura')],
                                              'users' => [include('id' => admin.id, 'erp_seller_id' => nil)])

      put url, params: { links: [{ erp_id: '1', user_id: agent.id }] }, headers: headers, as: :json
      expect(response).to have_http_status(:ok)
      expect(response.parsed_body['users']).to include(include('id' => agent.id, 'erp_seller_id' => '1'))

      put url, params: { links: [] }, headers: headers, as: :json
      expect(agent.account_users.first.erp_seller_id).to be_nil
    end

    it 'sin `links` no borra nada; otra empresa no guarda; el agente no entra' do
      agent.account_users.first.update!(erp_seller_id: '1')
      put url, params: {}, headers: headers, as: :json
      expect(response).not_to have_http_status(:ok)

      CrmSetting.for_account(account.reload).update!(erp_fingerprint: company.merge('guid' => 'otra', 'erp_type' => 'contpaq'))
      put url, params: { links: [] }, headers: headers, as: :json
      expect(response.parsed_body).to include('company_mismatch' => true)

      put url, params: { links: [] }, headers: agent.create_new_auth_token, as: :json
      expect(response).to have_http_status(:forbidden)
      expect(agent.account_users.first.erp_seller_id).to eq('1')
    end
  end
end
