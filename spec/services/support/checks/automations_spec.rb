require 'rails_helper'

# docs/agente_soporte_plan.md F13: «mi automatización no hizo nada».
RSpec.describe Support::Checks::Automations do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:grant) { Access::Grant.for(account.account_users.find_by(user: admin)) }
  let(:ventas) { create(:inbox, account: account, name: 'Ventas') }
  let(:soporte) { create(:inbox, account: account, name: 'Soporte') }
  let(:conversation) { create(:conversation, account: account, inbox: soporte) }
  let(:check) { described_class.new(account: account, user: admin, grant: grant) }
  let!(:rule) do
    create(:automation_rule, account: account, name: 'Bienvenida Ventas', event_name: 'conversation_created',
                             conditions: [{ 'attribute_key' => 'inbox_id', 'filter_operator' => 'equal_to', 'values' => [ventas.id],
                                            'query_operator' => nil }],
                             actions: [{ 'action_name' => 'add_label', 'action_params' => ['nuevo'] }])
  end

  def fire(conv)
    AutomationRuleListener.instance.conversation_created(Events::Base.new('conversation_created', Time.zone.now,
                                                                          { conversation: conv }))
  end

  def codes(report) = report.findings.map(&:code)

  before { [Support::AutomationLog.key(rule.id), Support::AutomationLog::SINCE_KEY].each { |key| Redis::Alfred.delete(key) } }
  after { [Support::AutomationLog.key(rule.id), Support::AutomationLog::SINCE_KEY].each { |key| Redis::Alfred.delete(key) } }

  it 'la bitácora guarda si se cumplió y, con la conversación, dice cuál condición no se cumple' do
    fire(conversation)
    fire(create(:conversation, account: account, inbox: ventas))
    expect(Support::AutomationLog.read(rule.id).pluck('result')).to eq(%w[matched no_match])

    report = check.call(rule: 'bienvenida', conversation: conversation.display_id)
    expect(report.target).to eq('Automatización «Bienvenida Ventas»')
    what = report.findings.find { |f| f.code == 'automation.rule.what' }
    expect(what.detail).to eq('Si Bandeja igual a Ventas → Agregar una etiqueta')
    no_match = report.findings.find { |f| f.code == 'automation.conversation.no_match' }
    expect(no_match.detail).to include('Hoy no se cumple: Bandeja igual a Ventas')
    expect(no_match.where).to eq('Ajustes › Automatizaciones › «Bienvenida Ventas»')
  end

  it 'una acción que truena queda con su error, en la regla y en el vistazo' do
    allow_any_instance_of(AutomationRules::ActionService).to receive(:add_label).and_raise(StandardError, 'etiqueta rota') # rubocop:disable RSpec/AnyInstance
    fire(create(:conversation, account: account, inbox: ventas))

    expect(Support::AutomationLog.read(rule.id).first).to include('result' => 'matched',
                                                                  'failures' => [{ 'action' => 'add_label', 'error' => 'etiqueta rota' }])
    report = check.call(rule: rule.id)
    expect(codes(report)).to include('automation.rule.failed.add_label')
    expect(check.call.findings.first).to have_attributes(status: 'fail', detail: include('«Agregar una etiqueta» falló: etiqueta rota'))
  end

  it 'apagada, sin correr, y no evaluada en la conversación' do
    rule.update!(active: false)
    report = check.call(rule: rule.id, conversation: conversation.display_id)
    expect(codes(report)).to include('automation.rule.inactive', 'automation.rule.no_runs', 'automation.conversation.not_evaluated')
  end

  it 'no dice «en los últimos 7 días» si la bitácora es más nueva' do
    expect(Support::AutomationLog.window_text).to eq('en los últimos 7 días')
    fire(conversation)
    expect(Support::AutomationLog.window_text).to start_with('desde el ')
  end

  it 'solo el Administrador' do
    agent = create(:user, account: account, role: :agent)
    agent_grant = Access::Grant.for(account.account_users.find_by(user: agent))
    expect { described_class.new(account: account, user: agent, grant: agent_grant).call }.to raise_error(ArgumentError, /Administrador/)
  end
end
