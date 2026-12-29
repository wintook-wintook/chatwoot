require 'rails_helper'

# G4 (docs/soporte_configuracion_o_codigo_plan.md §5): investigar solo, el borrador para el cliente y el caso de la falla.
RSpec.describe Support::AutoInvestigation do
  let(:kontrolya) { create(:account).tap { |a| a.enable_features!('case_management') } }
  let!(:admin) { create(:user, account: kontrolya, role: :administrator, email: 'soporte@kontrolya.test') }
  let(:company) { create(:account, name: 'Acme') }
  let(:notes) { CaseEvent.internal_note.order(:id).map { |event| event.payload['content'] } }

  around { |example| I18n.with_locale(:es) { example.run } }

  before do
    settings = { case_type_id: CaseType.ensure_defaults_for(kontrolya).first.id, requester_id: admin.id }
    create(:portal, slug: Assistant::GuidePublisher.portal_slug, account: kontrolya,
                    config: { default_locale: 'es', allowed_locales: %w[es], community: { case: settings } })
    allow(Support::Investigator::Database).to receive(:role?).and_return(true)
    turn_on
  end

  def turn_on(value: true, daily: 20)
    allow(GlobalConfigService).to receive(:load).and_call_original
    allow(GlobalConfigService).to receive(:load).with(Support::AutoInvestigation::ENABLED, nil).and_return(value)
    allow(GlobalConfigService).to receive(:load).with(Support::AutoInvestigation::DAILY, nil).and_return(daily)
  end

  def session(status = nil, company: self.company)
    SupportSession.open!(account: company, problem: 'el agente no contesta').tap do |opened|
      found = [Support::Finding.new(code: 'agent_turn.none.unproven', status: status || 'warn', title: 'No sé')]
      opened.record!(Support::Report.new(check: 'ai_agent', target: 'x', findings: found))
    end
  end

  def escalate(session) = Support::Escalation.new(session).raise!

  it 'apagada (como sale de fábrica), levantar un caso no investiga nada' do
    defaults = YAML.load_file(Rails.root.join('config/installation_config.yml')).index_by { |row| row['name'] }
    expect(defaults[described_class::ENABLED]['value']).to be(false)
    [false, 'false', nil, ''].each do |value|
      turn_on(value: value)
      expect { escalate(session) }.not_to have_enqueued_job(Support::InvestigateJob)
    end
    expect(SupportInvestigation.count).to eq(0)
  end

  it 'prendida, investiga una vez el caso sin causa comprobada' do
    opened = session
    expect { escalate(opened) }.to have_enqueued_job(Support::InvestigateJob).once
    expect(SupportInvestigation.last).to have_attributes(account: company, requested_by: nil, case_ticket: opened.case_ticket)
    expect { described_class.start(opened) }.not_to change(SupportInvestigation, :count)
  end

  it 'con la causa comprobada, no' do
    expect { escalate(session('fail')) }.not_to change(SupportInvestigation, :count)
  end

  it 'si la falla es nuestra sí investiga: se sabe de quién es, no por qué' do
    %w[agent_turn.ours.internal_error agent_turn.ours.file_not_sent].each do |code|
      opened = session
      opened.record!(Support::Report.new(check: 'ai_agent', findings: [Support::Finding.new(code: code, status: 'fail', title: 'Tronó')]))
      expect { escalate(opened) }.to change(SupportInvestigation, :count).by(1), code
    end
  end

  it 'el caso «Falla nuestra» de un error del servidor se investiga una vez; el de las colas, no' do
    fail_with = lambda do |code|
      SupportSession.open!(account: company, problem: 'no me deja guardar').tap do |opened|
        opened.record!(Support::Report.new(check: 'system', findings: [Support::Finding.new(code: code, status: 'fail', title: 'Falla')]))
      end
    end
    expect { Support::Escalation.new(fail_with.call('system.queue.stuck')).automatic! }.not_to change(SupportInvestigation, :count)
    ticket = nil
    expect { ticket = Support::Escalation.new(fail_with.call('system.server_error.sales_routes.create')).automatic! }
      .to change(SupportInvestigation, :count).by(1)
    again = fail_with.call('system.server_error.sales_routes.create')
    expect { Support::Escalation.new(again).automatic! }.not_to change(SupportInvestigation, :count)

    fault = Support::CodeFault.new(SupportInvestigation.last, line: 'app/x.rb:12', cause: 'Falta un dato.')
    expect { expect(fault.report!).to eq(ticket) }.not_to change(CaseTicket, :count)
    expect(notes.last).to include('app/x.rb:12')
    other = escalate(session)
    joined = Support::CodeFault.new(SupportInvestigation.find_by(case_ticket: other), line: 'app/x.rb:12', cause: 'Falta un dato.').report!
    expect(joined).to eq(ticket)
  end

  it 'al llegar al tope lo dice en el caso; las que pide una persona no cuentan' do
    turn_on(daily: 1)
    SupportInvestigation.create!(account: company, case_ticket: escalate(session('fail')), requested_by: admin)
    escalate(session)
    expect { escalate(session) }.not_to change(SupportInvestigation, :count)
    expect(notes.last).to include('tope de hoy')
  end

  it 'si falla, el caso se levanta igual' do
    allow(SupportInvestigation).to receive(:start!).and_raise('x')
    expect(escalate(session)).to be_persisted
  end

  describe Support::Investigator::Draft do
    it 'fijo si es nuestro o no se sabe; sin nombres internos en lo demás' do
      expect(described_class.new('codigo', 'Falló app/x.rb').text).to include('falla nuestra')
      expect(described_class.new('sin_confirmar', 'Es tu culpa').text).to include('otra conversación')
      expect(described_class.new('configuracion', 'Conecta un calendario en tu agente.').text).to eq('Conecta un calendario en tu agente.')
      ['Está en reply.rb', 'Motor2::Reply falla', 'Es un error de configuración', ''].each do |text|
        expect(described_class.new('configuracion', text).text).to be_nil, text
      end
    end
  end

  describe Support::CodeFault do
    def report(ticket, line: 'app/services/x.rb:12')
      described_class.new(SupportInvestigation.create!(account: SupportSession.find_by(case_ticket_id: ticket.id).account, case_ticket: ticket),
                          line: line, cause: 'No adjunta un solo archivo.').report!
    end

    it 'un caso por línea; a otra empresa la suma, y el caso del cliente lo dice' do
      first = escalate(session('fail'))
      fault = report(first)
      expect(fault).to have_attributes(title: 'Falla nuestra · No adjunta un solo archivo.', ticket_kind: 'incident',
                                       description: include('app/services/x.rb:12', 'Acme'))
      other = escalate(session('fail', company: create(:account, name: 'Beta')))
      expect(Array.new(2) { report(other) }.uniq).to eq([fault])
      expect(notes.grep(/También le pasa a Beta/).size).to eq(1)
      expect(Support::SystemFault.affected(fault.reload).size).to eq(2)
      expect(first.case_events.internal_note.last.payload['content']).to include('se pasó a desarrollo')
      expect(report(other, line: 'app/services/y.rb:3')).not_to eq(fault)
    end
  end

  describe 'el interruptor del Súper Administrador', type: :request do
    it 'se prende y se vuelve a apagar' do
      allow(GlobalConfigService).to receive(:load).and_call_original
      [true, false].each do |on|
        sign_in(create(:super_admin), scope: :super_admin)
        post '/super_admin/app_config?config=support_investigator', params: { app_config: { described_class::ENABLED => on.to_s } }
        expect(described_class.enabled?).to be(on)
      end
    end
  end
end
