require 'rails_helper'

# docs/soporte_eficiente_plan.md F5: «no salió mi mensaje programado».
RSpec.describe Support::Checks::Scheduled do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:wa_inbox) { create(:channel_whatsapp, account: account, sync_templates: false, validate_provider_config: false).inbox }
  let(:conversation) { create(:conversation, account: account, inbox: wa_inbox) }
  let(:api_conversation) { create(:conversation, account: account, inbox: create(:channel_api, account: account).inbox) }

  def schedule(at, conv: conversation, **attrs)
    ScheduledMessage.create!(account: account, conversation: conv, user: admin, content: 'Tu cita es mañana', scheduled_at: at, **attrs)
  end

  def template = { is_template: true, template_name: 'cita', template_language: 'es', template_category: 'UTILITY', message_type: 'template' }

  def check(user = admin, **)
    described_class.new(account: account, user: user, grant: Access::Grant.for(account.account_users.find_by(user: user))).call(**)
  end

  def codes(...) = check(...).findings.map { |item| item.code.delete_prefix('scheduled.') }

  def client_wrote(at) = create(:message, account: account, inbox: wa_inbox, conversation: conversation, message_type: :incoming, created_at: at)

  it 'los que no salieron: vencidos hace más de 3 días, atorados y plantilla en un canal que no es WhatsApp' do
    schedule(4.days.ago)
    schedule(1.hour.ago)
    schedule(1.hour.ago, conv: api_conversation, **template)
    expect(codes).to eq(%w[no_templates expired stuck])
    expect(check(conversation: api_conversation.display_id).findings.map(&:code)).to eq(['scheduled.no_templates'])
  end

  it 'el que está por salir no es falla; el de WhatsApp fuera de las 24 horas avisa antes' do
    schedule(1.minute.ago, conv: api_conversation)
    schedule(2.days.from_now, **template)
    expect(codes).to eq(['upcoming'])

    client_wrote(1.hour.ago)
    schedule(3.hours.from_now)
    expect(codes).to eq(['upcoming'])
    schedule(2.days.from_now)
    expect(check.findings.first).to have_attributes(code: 'scheduled.window', status: 'warn', action: include('plantilla'))
  end

  it 'con el trabajo real: el que salió, el que Meta rechazó, el recordatorio y el que se quedó a medias' do
    good = schedule(1.minute.ago, conv: api_conversation)
    bad = schedule(1.minute.ago)
    note = schedule(1.minute.ago, conv: api_conversation, message_type: 'private')
    ScheduledMessagesDeliveryJob.perform_now
    expect([good, bad, note].map { |item| item.reload.sent_at }).to all(be_present)
    conversation.messages.outgoing.last.update!(status: :failed, content_attributes: { external_error: '131047: Re-engagement message' })
    schedule(1.hour.ago, sent: true)

    report = check
    expect(report.findings.map(&:code)).to eq(%w[scheduled.failed scheduled.claimed scheduled.sent scheduled.note])
    expect(report.findings.first.detail).to include('24 horas')
    expect(report.findings.last).to have_attributes(status: 'ok', detail: include('al cliente no le llega'))
  end

  it 'un agente solo ve los suyos; sin ninguno lo dice; una conversación que no ve, no' do
    schedule(4.days.ago)
    expect(codes(agent)).to eq(['none'])
    expect { check(agent, conversation: conversation.display_id) }.to raise_error(ArgumentError)
  end
end
