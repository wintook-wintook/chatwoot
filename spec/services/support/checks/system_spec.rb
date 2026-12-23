require 'rails_helper'

# docs/agente_soporte_plan.md F7 (capa ④): «¿es falla nuestra?».
RSpec.describe Support::Checks::System do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:zone) { ActiveSupport::TimeZone['America/Mexico_City'] }
  let(:processes) { [{ 'queues' => described_class::QUEUES.keys }] }
  let(:latencies) { {} }

  def check(**)
    described_class.new(account: account, user: admin, grant: Access::Grant.for(account.account_users.find_by(user: admin)),
                        zone: zone).call(**)
  end

  def finding(report, code) = report.findings.find { |item| item.code == code }

  before do
    allow(Sidekiq::ProcessSet).to receive(:new).and_return(processes)
    allow(Sidekiq::Queue).to receive(:new) do |name|
      instance_double(Sidekiq::Queue, latency: latencies.fetch(name, 0), size: latencies.key?(name) ? 10 : 0)
    end
    allow(OnlineStatusTracker).to receive(:get_available_users).and_return({})
  end

  it 'sin fallas lo dice' do
    allow(ActionMailer::Base).to receive(:delivery_method).and_return(:smtp)
    expect(check.findings.map(&:code)).to eq(%w[system.ok])
  end

  context 'with the queues stopped' do
    let(:processes) { [] }

    it 'avisa que es nuestro y qué se detiene' do
      stopped = finding(check, 'system.queue.stopped')
      expect(stopped).to have_attributes(status: 'fail', action: start_with('No es algo que tú hayas hecho'))
    end
  end

  context 'with a late or idle queue' do
    let(:processes) { [{ 'queues' => described_class::QUEUES.keys - ['campaign_dispatch'] }] }
    let(:latencies) { { 'default' => 20 * 60, 'mailers' => 6 * 60, 'campaign_dispatch' => 30 } }

    it 'en palabras: qué se atrasa y cuánto' do
      report = check
      expect(finding(report, 'system.queue.default.late')).to have_attributes(status: 'fail', title: include('respuestas de la IA', '20 minutos'))
      expect(finding(report, 'system.queue.mailers.late').status).to eq('warn')
      expect(finding(report, 'system.queue.campaign_dispatch.idle').title).to eq('Nadie está procesando los envíos de campañas')
    end
  end

  it 'el error del servidor que se repite, y si les pasa a otras empresas' do
    create(:support_error_event_row, account: account, user: admin, occurrences: 3)
    other = create(:account)
    create(:support_error_event_row, account: other, user: create(:user, account: other), occurrences: 1)

    error = finding(check, 'system.server_error.contacts.create')
    expect(error.title).to eq('Falla del sistema al crear el contacto: se ha repetido 3 veces')
    expect(error.detail).to eq('También les pasa a otras empresas.')
  end

  it 'el reparto: cola desacomodada y conversaciones sin asignar con nadie en línea; las de la IA no cuentan' do
    inbox = create(:inbox, account: account, name: 'Ventas', enable_auto_assignment: true)
    create(:inbox_member, inbox: inbox, user: admin)
    create(:conversation, account: account, inbox: inbox, status: :open, assignee: nil, created_at: 1.hour.ago)
    with_ai = create(:conversation, account: account, inbox: inbox, status: :open, assignee: nil, created_at: 1.hour.ago)
    create(:contact_tracking, account: account, inbox: inbox, contact: with_ai.contact, conversation_id: with_ai.id)
    Redis::Alfred.delete(format(Redis::Alfred::ROUND_ROBIN_AGENTS, inbox_id: inbox.id)) # al crear la conversación el reparto la reacomoda

    report = check
    expect(finding(report, 'system.assignment.queue_out_of_sync').title).to include('«Ventas»')
    expect(finding(report, 'system.assignment.nobody_online').title).to start_with('«Ventas»: 1 conversación sin asignar')

    allow(OnlineStatusTracker).to receive(:get_available_users).and_return({ admin.id.to_s => 'online' })
    expect(finding(check, 'system.assignment.unassigned')).to be_present
  end

  it 'los correos del sistema sin servidor de correo' do
    allow(ActionMailer::Base).to receive(:delivery_method).and_return(:sendmail)
    allow(File).to receive(:executable?).and_call_original
    allow(File).to receive(:executable?).with(described_class::SENDMAIL).and_return(false)

    expect(finding(check, 'system.mail.not_configured').detail).to include('olvidé mi contraseña')
  end
end
