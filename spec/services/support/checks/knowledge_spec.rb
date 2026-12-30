require 'rails_helper'

# docs/agente_soporte_plan.md F14: «mi agente no sabe lo que le enseñé», «no lee mi hoja», «no encuentra el saldo».
RSpec.describe Support::Checks::Knowledge do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:check) { described_class.new(account: account, user: admin, grant: Access::Grant.for(account.account_users.find_by(user: admin))) }
  let(:connection) do
    ExternalDbConnection.create!(account: account, name: 'SAE', engine: :firebird, erp_type: :sae, host: 'erp.test', port: 3050, database: 'db')
  end
  let(:query) { connection.external_db_queries.create!(account: account, name: 'saldo', sql_template: 'SELECT 1 FROM RDB$DATABASE') }
  let(:keys) { [] }

  def codes(report) = report.findings.map(&:code)
  def track(key) = (keys << key) && key

  after { keys.each { |key| Redis::Alfred.delete(key) } }

  it 'predefinidas con falla y su motivo, Doc con error al sincronizar, nunca sincronizado y hoja en vivo que no se lee' do
    create(:canned_response, account: account, short_code: 'x').tap do |canned|
      canned.update_columns(embedding_status: 'failed', embedding_error: 'Sin saldo en OpenAI') # rubocop:disable Rails/SkipsModelValidations
    end
    create(:knowledge_source, account: account, name: 'Manual', source_type: 'google_doc', sync_status: 'error',
                              config: { 'last_error' => 'El archivo ya no está compartido' })
    create(:knowledge_source, account: account, name: 'Precios', source_type: 'google_doc')
    sheet = create(:knowledge_source, account: account, name: 'Saldos', source_type: 'google_sheet', last_synced_at: 1.day.ago)
    track(Support::ResourceStatus.key('sheet_live', sheet.id))
    Support::ResourceStatus.error!('sheet_live', sheet.id, StandardError.new('403 forbidden'))

    report = check.call
    expect(codes(report)).to include('knowledge.canned.failed', 'knowledge.source.sync_error', 'knowledge.source.never_synced',
                                     'knowledge.source.live_error')
    expect(report.findings.find { |f| f.code == 'knowledge.canned.failed' }.detail).to eq('Sin saldo en OpenAI')
    expect(report.findings.find { |f| f.code == 'knowledge.source.sync_error' })
      .to have_attributes(detail: 'El archivo ya no está compartido', where: 'Base de Conocimiento › «Manual»')
  end

  it 'dice qué hacer según de quién es la falla de Google, no siempre «compártela»' do
    { 'reconnect' => /Vuelve a conectar/, 'limit' => /Espera/, 'ours' => /caso a soporte/, 'openai' => /saldo de OpenAI/ }.each do |kind, action|
      source = create(:knowledge_source, account: account, name: "Manual #{kind}", source_type: 'google_doc', sync_status: 'error',
                                         config: { 'last_error' => 'x', 'last_error_kind' => kind })
      expect(check.call(source: source.name).findings.first.action).to match(action)
    end
  end

  it 'el ERP: guarda el último error al consultar (sin probar la conexión) y lo dice en palabras; el parámetro mal dado no cuenta' do
    track(Support::ResourceStatus.key('erp', connection.id))
    expect(check.call(source: 'SAE').findings.map(&:code)).to eq(['knowledge.erp.unknown'])

    allow(ExternalDb::AdapterFactory).to receive(:build).and_raise(StandardError, 'Your user name and password are not defined')
    expect { ExternalDb::QueryRunner.new(query).perform }.to raise_error(StandardError)

    report = check.call
    erp = report.findings.find { |f| f.code == 'knowledge.erp.error' }
    expect(erp).to have_attributes(title: '«SAE»: El ERP rechazó el usuario o la contraseña', detail: include('(saldo)'))

    adapter = double(limit_rows: 'SELECT 1', select: [{ 'A' => 1 }], close: nil, inline_binds?: false) # rubocop:disable RSpec/VerifiedDoubles
    allow(ExternalDb::AdapterFactory).to receive(:build).and_return(adapter)
    ExternalDb::QueryRunner.new(query).perform
    expect(codes(check.call)).not_to include('knowledge.erp.error')
    expect(codes(check.call(source: 'sae'))).to eq(['knowledge.erp.ok'])

    by_rfc = connection.external_db_queries.create!(account: account, name: 'por_rfc', sql_template: 'SELECT 1 WHERE :rfc IS NULL',
                                                    params_schema: [{ 'key' => 'rfc', 'type' => 'string', 'required' => true }])
    expect { ExternalDb::QueryRunner.new(by_rfc, {}).perform }.to raise_error(ExternalDb::QueryRunner::ParamError)
    expect(codes(check.call(source: 'sae'))).to eq(['knowledge.erp.ok'])
  end

  it 'sin acceso a Agentes IA no revisa' do
    agent = create(:user, account: account, role: :agent)
    grant = Access::Grant.for(account.account_users.find_by(user: agent))
    allow(grant).to receive(:allowed?).with('ai_agents').and_return(false)
    expect { described_class.new(account: account, user: agent, grant: grant).call }.to raise_error(ArgumentError, /Agentes IA/)
  end
end
