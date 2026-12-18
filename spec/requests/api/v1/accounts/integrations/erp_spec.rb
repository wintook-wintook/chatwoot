# frozen_string_literal: true

require 'rails_helper'

# CrmZeus S0.1 — Ajustes › Integraciones › «Sistema administrativo (ERP)».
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

  def setting = CrmSetting.for_account(account.reload)

  it 'sin conexión responde vacío y la integración aparece sin conectar' do
    get url, headers: admin.create_new_auth_token, as: :json

    expect(response.parsed_body).to eq('connection' => nil, 'company' => nil, 'linked_count' => 0)
    expect(Integrations::App.find(id: 'erp').enabled?(account)).to be(false)
  end

  it 'al conectar crea la conexión, la deja como la del ERP y nunca devuelve la contraseña' do
    put_form

    expect(response).to have_http_status(:ok)
    connection = setting.external_db_connection
    expect(connection).to have_attributes(name: 'Sistema administrativo (ERP)', erp_type: 'contpaq', engine: 'mssql',
                                          host: 'erp.test', port: 1433, database: 'adPanchitos', username: 'sa', read_only: true)
    expect(connection.password).to eq('secreta')
    expect(connection.options).to include('tds_version' => '7.4', 'erp_integration' => true)
    expect(response.parsed_body['connection']).to include('host' => 'erp.test', 'has_password' => true)
    expect(response.body).not_to include('secreta')
    expect(Integrations::App.find(id: 'erp').enabled?(account)).to be(true)
  end

  it 'al editar conserva la contraseña si viene vacía y no crea otra conexión' do
    put_form
    put_form(form.merge(host: 'nuevo.test', password: ''))

    expect(account.external_db_connections.count).to eq(1)
    expect(setting.external_db_connection).to have_attributes(host: 'nuevo.test', password: 'secreta')
  end

  it 'edita la conexión que ya estaba elegida (antes se elegía en Parámetros)' do
    old = account.external_db_connections.create!(name: 'Contpaq Matriz', engine: :mssql, erp_type: :contpaq, host: 'a.test',
                                                  port: 1433, database: 'adA')
    CrmSetting.for_account(account).update!(external_db_connection: old)

    put_form(form.merge(password: ''))

    expect(old.reload).to have_attributes(name: 'Contpaq Matriz', host: 'erp.test')
    expect(account.external_db_connections.count).to eq(1)
  end

  it 'rechaza un ERP que no se sincroniza y un motor que no le corresponde' do
    put_form(form.merge(erp_type: 'generic'))
    expect(response).to have_http_status(:unprocessable_entity)

    put_form(form.merge(erp_type: 'microsip', engine: 'mssql'))
    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.parsed_body['error']).to include('Firebird')
    expect(setting.external_db_connection).to be_nil
  end

  it 'SAE acepta Firebird o SQL Server' do
    put_form(form.merge(erp_type: 'sae', engine: 'firebird', port: 3050, database: '/sae/SAE80EMPRE01.FDB', company_suffix: '01'))

    expect(response).to have_http_status(:ok)
    expect(setting.external_db_connection).to have_attributes(engine: 'firebird', company_suffix: '01')
    expect(setting.external_db_connection.options).not_to have_key('tds_version')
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

  it 'al desconectar borra la conexión que creó si nada más la usa' do
    put_form

    delete url, headers: admin.create_new_auth_token, as: :json

    expect(setting.external_db_connection_id).to be_nil
    expect(account.external_db_connections.count).to eq(0)
  end

  it 'al desconectar conserva la conexión si tiene consultas' do
    put_form
    setting.external_db_connection.external_db_queries.create!(account: account, name: 'saldo_cliente', sql_template: 'SELECT 1',
                                                               row_limit: 10)

    delete url, headers: admin.create_new_auth_token, as: :json

    expect(setting.external_db_connection_id).to be_nil
    expect(account.external_db_connections.count).to eq(1)
  end

  it 'solo el Administrador' do
    get url, headers: agent.create_new_auth_token, as: :json

    expect(response).to have_http_status(:unauthorized)
  end
end
