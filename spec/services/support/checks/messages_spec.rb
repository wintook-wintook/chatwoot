require 'rails_helper'

# docs/agente_soporte_plan.md F4 (capa ① mensajes): «no salen mis mensajes», «a este cliente no le llegó».
RSpec.describe Support::Checks::Messages do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:zone) { ActiveSupport::TimeZone['America/Mexico_City'] }
  let(:wa_inbox) { create(:channel_whatsapp, account: account, sync_templates: false, validate_provider_config: false).inbox }
  let(:tg_inbox) { create(:channel_telegram, account: account).inbox }
  let(:conversation) { create(:conversation, account: account, inbox: wa_inbox) }

  def grant_for(user) = Access::Grant.for(account.account_users.find_by(user: user))

  def check(user = admin, **) = described_class.new(account: account, user: user, grant: grant_for(user), zone: zone).call(**)

  def failed(conv, error, **attrs)
    create(:message, account: account, inbox: conv.inbox, conversation: conv, message_type: :outgoing, status: :failed,
                     content_attributes: { external_error: error }, **attrs)
  end

  before do
    allow_any_instance_of(Channel::Telegram).to receive(:setup_telegram_webhook) # rubocop:disable RSpec/AnyInstance
  end

  it 'junta los que no salieron por motivo, el más repetido primero, con conversaciones y qué hacer' do
    2.times { failed(conversation, '131047: Re-engagement message') }
    failed(conversation, '{"error":{"message":"Invalid OAuth access token","code":190}}')

    report = check
    expect(report.findings.map(&:code)).to eq(%w[message.whatsapp.131047 message.whatsapp.190])
    window = report.findings.first
    expect(window.title).to eq('Pasaron más de 24 horas desde el último mensaje del cliente')
    expect(window.detail).to include('2 mensajes, el último el', "«#{wa_inbox.name}»", "conversaciones ##{conversation.display_id}")
    expect(window.action).to include('plantilla aprobada')
  end

  it 'Telegram por el texto; por conversación y por bandeja' do
    tg_conversation = create(:conversation, account: account, inbox: tg_inbox)
    failed(tg_conversation, '403, Forbidden: bot was blocked by the user')
    failed(conversation, '131026: Message undeliverable')

    expect(check(conversation_id: tg_conversation.display_id).findings.map(&:code)).to eq(%w[message.telegram.bot_blocked])
    expect(check(inbox_id: wa_inbox.id).target).to eq("Mensajes de «#{wa_inbox.name}»")
    expect(check(inbox_id: wa_inbox.id).findings.map(&:code)).to eq(%w[message.whatsapp.131026])
  end

  it 'los que se quedaron «enviándose» y, si no hay nada, lo dice' do
    expect(check.findings.map(&:code)).to eq(%w[message.none_failed])

    create(:message, account: account, inbox: wa_inbox, conversation: conversation, message_type: :outgoing, status: :progress,
                     created_at: 1.hour.ago)
    expect(check.findings.first).to have_attributes(code: 'message.stuck', status: 'warn')
  end

  it 'solo lo que la persona ve: las bandejas donde no está no cuentan; viejos y notas privadas tampoco' do
    failed(conversation, '131047: Re-engagement message')
    failed(conversation, '131047: Re-engagement message', private: true)
    failed(conversation, '131047: Re-engagement message', created_at: 10.days.ago)

    expect(check(agent).findings.map(&:code)).to eq(%w[message.none_failed])
    expect { check(agent, inbox_id: wa_inbox.id) }.to raise_error(ArgumentError)
    expect(check.findings.first.detail).to include('1 mensaje,')
    expect(check(days: 30).findings.first.detail).to include('2 mensajes,')
  end
end
