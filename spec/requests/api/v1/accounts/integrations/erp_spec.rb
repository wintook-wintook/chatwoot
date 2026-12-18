# frozen_string_literal: true

require 'rails_helper'

# CrmZeus S0.1 — Ajustes › Integraciones › «Sistema administrativo (ERP)»: independiente de Conexiones ERP.
RSpec.describe 'Integración Sistema administrativo (ERP)' do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:url) { "/api/v1/accounts/#{account.id}/integrations/erp" }
  let(:form) do
    { erp_type: 'contpaq', engine: 'mssql', host: 'erp.test', port: 1433, database: 'adPanchitos', username: 'sa',
      password: 'secreta', tds_version: '7.4' }
  end

  def put_form(values = form)
    put url, params: { connection: values }, headers: admin.create_new_auth_token, as: :json
  end

  def stored = account.reload.crm_setting&.erp_connection
  def connection = Crm::Sync::ErpConnection.for(account.reload)

  it 'sin conexión responde vacío y la integración aparece sin conectar' do
    get url, headers: admin.create_new_auth_token, as: :json

    expect(response.parsed_body).to eq('connection' => nil, 'company' => nil, 'linked_count' => 0)
    expect(Integrations::App.find(id: 'erp').enabled?(account)).to be(false)
  end

  it 'se conecta sin ninguna Conexión ERP y no aparece en esa lista; la contraseña va cifrada y nunca sale' do
    put_form

    expect(response).to have_http_status(:ok)
    expect(account.external_db_connections.count).to eq(0)
    expect(stored).to include('erp_type' => 'contpaq', 'engine' => 'mssql', 'host' => 'erp.test', 'port' => 1433,
                              'database' => 'adPanchitos', 'username' => 'sa', 'tds_version' => '7.4')
    expect(stored['password']).to start_with('enc:')
    expect(connection.password).to eq('secreta')
    expect(response.body).not_to include('secreta', 'enc:')
  end

  it 'ya conectada la muestra y la integración aparece conectada' do
    put_form

    expect(response.parsed_body['connection']).to include('name' => 'Sistema administrativo (ERP)', 'has_password' => true)
    expect(Integrations::App.find(id: 'erp').enabled?(account)).to be(true)
  end

  it 'borrar Conexiones ERP no la toca' do
    other = account.external_db_connections.create!(name: 'Otra', engine: :mssql, erp_type: :contpaq, host: 'a.test', port: 1433,
                                                    database: 'adA')
    put_form
    other.destroy!

    expect(connection).to have_attributes(host: 'erp.test', database: 'adPanchitos')
  end

  it 'al editar conserva la contraseña si viene vacía' do
    put_form
    put_form(form.merge(host: 'nuevo.test', password: ''))

    expect(connection).to have_attributes(host: 'nuevo.test', password: 'secreta')
  end

  it 'pide contraseña la primera vez' do
    put_form(form.merge(password: ''))

    expect(response).to have_http_status(:unprocessable_entity)
    expect(stored).to be_nil
  end

  it 'rechaza un ERP que no se sincroniza y un motor que no le corresponde' do
    put_form(form.merge(erp_type: 'generic'))
    expect(response).to have_http_status(:unprocessable_entity)

    put_form(form.merge(erp_type: 'microsip', engine: 'mssql'))
    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.parsed_body['error']).to include('Firebird')

    put_form(form.merge(engine: 'oracle'))
    expect(response).to have_http_status(:unprocessable_entity)
    expect(stored).to be_nil
  end

  it 'SAE acepta Firebird con su número de empresa; los demás no lo guardan' do
    put_form(form.merge(erp_type: 'sae', engine: 'firebird', port: 3050, database: '/sae/SAE80EMPRE01.FDB', company_suffix: '01'))

    expect(response).to have_http_status(:ok)
    expect(stored).to include('engine' => 'firebird', 'company_suffix' => '01')
    expect(stored).not_to have_key('tds_version')

    put_form(form.merge(company_suffix: '01'))
    expect(stored).not_to have_key('company_suffix')
  end

  it 'probar la conexión dice a qué empresa apunta' do
    put_form
    adapter = instance_double(ExternalDb::Adapters::Mssql, ping: 'SQL Server OK', close: nil,
                                                           select: [{ 'CGUIDEMPRESA' => 'g', 'CRFCEMPRESA' => 'AAA010101AAA',
                                                                      'CNOMBREEMPRESA' => 'Panchitos Corp.' }])
    allow(ExternalDb::AdapterFactory).to receive(:build).and_return(adapter)

    post "#{url}/test", headers: admin.create_new_auth_token, as: :json

    expect(response.parsed_body).to include('ok' => true, 'info' => 'SQL Server OK',
                                            'company' => { 'name' => 'Panchitos Corp.', 'rfc' => 'AAA010101AAA' })
  end

  it 'si la prueba falla regresa el error sin tronar' do
    put_form
    allow(ExternalDb::AdapterFactory).to receive(:build).and_raise(StandardError, 'Login failed')

    post "#{url}/test", headers: admin.create_new_auth_token, as: :json

    expect(response.parsed_body).to eq('ok' => false, 'error' => 'Login failed')
  end

  it 'al desconectar se borra la conexión' do
    put_form

    delete url, headers: admin.create_new_auth_token, as: :json

    expect(response.parsed_body['connection']).to be_nil
    expect(stored).to be_nil
    expect(Integrations::App.find(id: 'erp').enabled?(account.reload)).to be(false)
  end

  it 'solo el Administrador' do
    get url, headers: agent.create_new_auth_token, as: :json

    expect(response).to have_http_status(:unauthorized)
  end
end
