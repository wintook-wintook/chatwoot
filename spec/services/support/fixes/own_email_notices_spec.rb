require 'rails_helper'

# docs/agente_soporte_plan.md §10.2 F19: el mecanismo «Arreglar» y su piloto A6 (tus avisos por correo apagados).
RSpec.describe 'Agente de soporte · Arreglar (F19)' do # rubocop:disable RSpec/DescribeClass
  let(:account) { create(:account) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:grant) { Access::Grant.for(account.account_users.find_by(user: agent)) }
  let(:setting) { agent.notification_settings.find_by(account_id: account.id) }
  let(:tools) { Assistant::Tools.new(account: account, user: agent, grant: grant, zone: Time.zone) }
  let(:executor) { Assistant::Executor.new(account: account, user: agent, grant: grant, zone: Time.zone) }

  before do
    allow(Support::Checks::System).to receive(:mail_down?).and_return(false)
    setting.update!(selected_email_flags: [:email_conversation_mention], selected_push_flags: [])
  end

  def check! = tools.call('support_check', { 'checks' => ['access'], 'problem' => 'no me llegan los avisos' })

  it 'la revisión deja una tarjeta «Arreglar» con lo que va a cambiar; el modelo solo ve su título' do
    outcome = check!
    card = outcome[:proposals].first
    expect(card).to include('type' => 'support_fix', 'status' => 'pending')
    expect(card['payload'].keys).to eq(['ticket'])
    expect(card['labels']['rows'].first.last).to include('«Una conversación ha sido asignada a ti»')
    expect(outcome[:result][:fixes_offered]).to eq([card['labels']['rows'].first.last])
  end

  it 'confirmar: aplica, deja bitácora con el antes, y la ficha no sirve dos veces' do
    ticket = check![:proposals].first['payload']['ticket']
    result = executor.call('support_fix', { 'ticket' => ticket, 'key' => 'otro', 'params' => { 'x' => 1 } })

    expect(result['label']).to eq('Listo: ya quedó arreglado.')
    expect(setting.reload.email_conversation_assignment).to be(true)
    log = SupportFixLog.find(result['fix_log_id'])
    expect(log).to have_attributes(fix_key: 'own_email_notices', finding_code: 'access.notifications.email_off', user_id: agent.id,
                                   source: 'panel', params: {})
    expect(log.before['email_flags']).to eq(['email_conversation_mention'])

    expect { executor.call('support_fix', { 'ticket' => ticket }) }.to raise_error(Assistant::Executor::Refused, /ya venció o ya se usó/)
  end

  it 'si ya estaba arreglado no toca nada; la ficha de otra persona no sirve' do
    ticket = check![:proposals].first['payload']['ticket']
    setting.update!(selected_email_flags: Support::Checks::Access::KEY_TYPES.keys.map { |type| :"email_#{type}" })
    expect(executor.call('support_fix', { 'ticket' => ticket })['label']).to eq('Ya estaba arreglado: no cambié nada.')
    expect(SupportFixLog.count).to eq(0)

    setting.update!(selected_email_flags: [])
    other = create(:user, account: account, role: :agent)
    theirs = Support::FixTicket.issue!(account: account, user: other, fix: { 'key' => 'own_email_notices', 'params' => {} })
    expect { executor.call('support_fix', { 'ticket' => theirs }) }.to raise_error(Assistant::Executor::Refused)
  end

  it 'desde F23 (D17a) también salen en el chat del Centro de ayuda, y la bitácora dice «portal»' do
    tools.support_source = 'portal'
    ticket = check![:proposals].first['payload']['ticket']
    executor.call('support_fix', { 'ticket' => ticket })
    expect(SupportFixLog.last.source).to eq('portal')
  end
end
