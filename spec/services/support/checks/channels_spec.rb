require 'rails_helper'

# docs/agente_soporte_plan.md F3 (capa ① canales): «no recibo», «no envía», «no me llegan los correos».
RSpec.describe Support::Checks::Channels do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:zone) { ActiveSupport::TimeZone['America/Mexico_City'] }
  let(:email_channel) { create(:channel_email, account: account, imap_enabled: true) }
  let(:email_inbox) { email_channel.inbox }

  def grant_for(user) = Access::Grant.for(account.account_users.find_by(user: user))

  def check(user = admin, **) = described_class.new(account: account, user: user, grant: grant_for(user), zone: zone).call(**)

  def finding(report, suffix) = report.findings.find { |item| item.code.end_with?(suffix) }

  def message_at(inbox, type, time, **attrs)
    conversation = create(:conversation, account: account, inbox: inbox, last_activity_at: time)
    create(:message, account: account, inbox: inbox, conversation: conversation, message_type: type, created_at: time, **attrs)
  end

  after { Redis::Alfred.delete(Support::ImapStatus.key(email_inbox.id)) }

  it 'el buzón con la contraseña rechazada: qué pasa, desde cuándo y qué hacer' do
    response = Struct.new(:data).new(Struct.new(:text).new('[AUTHENTICATIONFAILED] Invalid credentials (Failure)'))
    Support::ImapStatus.ok!(email_channel, emails: 3)
    Support::ImapStatus.error!(email_channel, Net::IMAP::NoResponseError.new(response))

    imap = finding(check(inbox_id: email_inbox.id), 'imap_auth')
    expect(imap).to have_attributes(code: 'channel.email.imap_auth', status: 'fail')
    expect(imap.title).to include('contraseña fueron rechazados')
    expect(imap.detail).to include('AUTHENTICATIONFAILED', 'falla desde', 'última lectura buena')
    expect(imap.action).to include('contraseña de aplicación')
  end

  it 'la lectura del buzón: buena, atrasada, sin registro, o solo reenvío' do
    Support::ImapStatus.ok!(email_channel)
    expect(finding(check(inbox_id: email_inbox.id), 'imap_ok').status).to eq('ok')

    travel_to(1.hour.from_now) { expect(finding(check(inbox_id: email_inbox.id), 'imap_stale').status).to eq('warn') }

    Redis::Alfred.delete(Support::ImapStatus.key(email_inbox.id))
    expect(finding(check(inbox_id: email_inbox.id), 'imap_unknown').status).to eq('unknown')

    email_channel.update!(imap_enabled: false)
    expect(finding(check(inbox_id: email_inbox.id), 'forward_only').detail).to include(email_channel.forward_to_email)
  end

  it 'desconectada, sin mensajes desde hace días y con mensajes que no salieron' do
    allow_any_instance_of(Channel::Email).to receive(:reauthorization_required?).and_return(true) # rubocop:disable RSpec/AnyInstance
    message_at(email_inbox, :incoming, 5.days.ago)
    message_at(email_inbox, :outgoing, 1.day.ago, status: :failed)

    report = check(inbox_id: email_inbox.id)
    expect(finding(report, 'reauthorization_required')).to have_attributes(status: 'fail', where: include('«'))
    expect(finding(report, 'quiet').title).to start_with('No ha llegado nada desde el')
    expect(finding(report, 'failed_messages').title).to eq('1 mensaje no salió en los últimos 7 días')
  end

  it 'el chat del sitio en silencio no es falla' do
    widget = create(:channel_widget, account: account).inbox
    expect(finding(check(inbox_id: widget.id), 'no_inbound').status).to eq('ok')
  end

  it 'de un vistazo: solo las bandejas donde está, con su peor estado; las demás no existen para él' do
    mine = create(:channel_api, account: account).inbox
    create(:inbox_member, user: agent, inbox: mine)
    email_inbox

    report = check(agent)
    expect(report.findings.map(&:title)).to eq(["«#{mine.name}» (API)"])
    expect { check(agent, inbox_id: email_inbox.id) }.to raise_error(ArgumentError, /no estás en ella/)
    expect(check(admin).findings.size).to eq(2)
  end

  it 'una bandeja que no se pudo revisar sigue en la lista y no tumba a las demás' do
    slow = create(:channel_api, account: account).inbox
    email_inbox
    allow(Support::LastMessage).to receive(:new).and_call_original
    allow(Support::LastMessage).to receive(:new).with(slow).and_raise(ActiveRecord::QueryCanceled)

    report = check
    expect(report.findings.size).to eq(2)
    expect(report.findings.find { |item| item.title.include?(slow.name) })
      .to have_attributes(status: 'unknown', detail: 'No se pudo revisar en este momento.')
  end

  it 'si no se alcanzó a revisar toda la bandeja, no dice «nunca»' do
    allow(Support::LastMessage).to receive(:new).and_return(instance_double(Support::LastMessage, at: :unknown))
    report = check(inbox_id: email_inbox.id)
    expect(finding(report, 'inbound_unknown').status).to eq('unknown')
    expect(finding(report, 'no_inbound')).to be_nil
  end

  it 'WhatsApp Cloud a fondo: el Diagnóstico con Meta, con qué hacer' do
    channel = create(:channel_whatsapp, account: account, provider: 'whatsapp_cloud', sync_templates: false, validate_provider_config: false)
    health = instance_double(Whatsapp::HealthCheckService, perform: { checks: [
                               { key: 'webhook', group: 'receive', status: 'fail', action: 'subscribe',
                                 title: 'Meta no te está mandando los mensajes', detail: nil },
                               { key: 'token', group: 'receive', status: 'ok', action: nil, title: 'El token es válido', detail: nil },
                               { key: 'failed', group: 'send', status: 'warn', action: nil, title: '3 envíos fallaron', detail: nil,
                                 lines: ['3 · Pasaron más de 24 horas'] }
                             ] })
    allow(Whatsapp::HealthCheckService).to receive(:new).and_return(health)

    report = check(inbox_id: channel.inbox.id)
    expect(finding(report, 'whatsapp.webhook')).to have_attributes(status: 'fail', action: include('Suscribir de nuevo'),
                                                                   where: include('Diagnóstico'))
    expect(finding(report, 'whatsapp.failed').detail).to eq('3 · Pasaron más de 24 horas')
    check(inbox_id: channel.inbox.id, deep: false)
    expect(Whatsapp::HealthCheckService).to have_received(:new).once
  end

  it 'la app de Meta mal configurada es falla nuestra: nunca manda al cliente a Super Admin' do
    channel = create(:channel_whatsapp, account: account, provider: 'whatsapp_cloud', sync_templates: false, validate_provider_config: false)
    failed = { key: 'app', group: 'system', status: 'fail', action: nil, detail: nil, title: I18n.t('whatsapp_health.checks.app.fail', locale: :es) }
    allow(Whatsapp::HealthCheckService).to receive(:new).and_return(instance_double(Whatsapp::HealthCheckService, perform: { checks: [failed] }))

    found = check(inbox_id: channel.inbox.id).findings.find { |item| item.code == Support::SystemFault::META_APP }
    expect(found).to have_attributes(status: 'fail', action: Support::Checks::ChannelLive::OURS)
    expect(found.to_h.to_s).not_to match(/super admin/i)
  end

  describe Inboxes::FetchImapEmailsJob do
    it 'guarda la última lectura buena y el error de conexión, sin cambiar lo que hace' do
      service = instance_double(Imap::FetchEmailService, perform: [])
      allow(Imap::FetchEmailService).to receive(:new).and_return(service)
      described_class.perform_now(email_channel)
      expect(Support::ImapStatus.read(email_inbox.id)).to include('ok' => true, 'emails' => 0)

      allow(service).to receive(:perform).and_raise(Errno::ECONNREFUSED)
      described_class.perform_now(email_channel)
      expect(Support::ImapStatus.read(email_inbox.id)).to include('ok' => false, 'kind' => 'connection', 'last_ok_at' => be_present)
    end
  end
end
