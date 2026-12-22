require 'rails_helper'

# docs/agente_soporte_plan.md F18 (llamadas de WhatsApp): «no me entra la llamada».
RSpec.describe Support::Checks::Rules::Calls do
  let(:account) { create(:account) }
  let(:channel) { calling_channel(account: account) }
  let(:inbox) { channel.inbox }
  let(:agent) { create(:user, account: account, role: :agent) }

  def check(user = agent) = described_class.new(account: account, user: user, grant: Access::Grant.for(account.account_users.find_by(user: user)))
  def codes(report) = report.findings.map(&:code)
  def config!(**values) = channel.update_columns(provider_config: channel.provider_config.merge(values.stringify_keys)) # rubocop:disable Rails/SkipsModelValidations

  it 'activadas: a quién suena (y que a ti no si no estás en la bandeja) y cómo terminaron las de 7 días' do
    contact = create(:contact, account: account)
    conversation = create(:conversation, account: account, inbox: inbox, contact: contact)
    %w[completed no_answer no_answer].each_with_index do |status, i|
      Call.create!(account: account, inbox: inbox, contact: contact, conversation: conversation, direction: :incoming,
                   provider_call_id: "c#{i}", status: status)
    end

    report = check.call(inbox: inbox.name)
    expect(codes(report)).to eq(%w[rules.calls.not_member rules.calls.recent])
    expect(report.findings.last.title).to end_with('3 llamadas entrantes en 7 días (2 nadie contestó)')

    create(:inbox_member, user: agent, inbox: inbox)
    expect(check.call.findings.first).to have_attributes(code: 'rules.calls.ring', detail: include('al asignado si está en línea'))
  end

  it 'apagadas, solo salientes, o el aviso de Meta marcado a mano sin que haya llegado ninguna' do
    config!(calling_enabled: false)
    expect(codes(check.call)).to eq(['rules.calls.off'])

    config!(calling_enabled: true, calling_direction: 'outbound')
    expect(codes(check.call)).to eq(['rules.calls.outbound_only'])

    config!(calling_direction: 'both', calls_webhook: 'manual')
    expect(check.call.findings.first).to have_attributes(code: 'rules.calls.manual_webhook', status: 'fail')
  end

  it 'la cuenta sin llamadas' do
    inbox
    account.disable_features!('whatsapp_calls')
    expect(codes(check.call)).to eq(['rules.calls.feature_off'])
  end
end
