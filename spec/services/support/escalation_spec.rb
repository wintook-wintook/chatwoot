require 'rails_helper'

# docs/agente_soporte_plan.md F10 (D6): el caso a soporte con el diagnóstico.
RSpec.describe Support::Escalation do
  let(:kontrolya) { create(:account).tap { |a| a.enable_features!('case_management') } }
  let!(:admin) { create(:user, account: kontrolya, role: :administrator, name: 'Soporte Kontrolya', email: 'soporte@kontrolya.test') }
  let(:case_type) { CaseType.ensure_defaults_for(kontrolya).first }
  let(:acme) { create(:account, name: 'Acme') }
  let(:user) { create(:user, account: acme, name: 'Pedro', email: 'pedro@acme.com') }

  def session_with(*findings, account: acme, someone: user)
    SupportSession.open!(account: account, user: someone, problem: 'no me llegan los correos').tap do |session|
      session.record!(Support::Report.new(check: 'system', target: 'Fallas del sistema', findings: findings))
    end
  end

  def finding(code, status = 'fail', title = 'Falla') = Support::Finding.new(code: code, status: status, title: title, detail: 'detalle')

  before do
    create(:portal, slug: Assistant::GuidePublisher.portal_slug, account: kontrolya,
                    config: { default_locale: 'es', allowed_locales: %w[es], community: { case: { case_type_id: case_type.id, priority: 'high' } } })
  end

  around { |example| I18n.with_locale(:es) { example.run } }

  it 'el caso que confirmó el usuario: en Tickets de Kontrolya, con empresa, usuario, lo revisado y lo que salió mal' do
    session = session_with(finding('channel.email.imap_auth', 'fail', 'Contraseña rechazada'))
    ticket = described_class.new(session).raise!(note: 'Ya cambié la contraseña')

    expect(ticket).to have_attributes(account_id: kontrolya.id, requester_id: admin.id, priority: 'high',
                                      title: start_with('Soporte · Acme · «no me llegan'))
    expect(ticket.description).to include('pedro@acme.com', 'Contraseña rechazada', 'channel.email.imap_auth', 'Ya cambié la contraseña')
    expect(session.reload).to have_attributes(status: 'escalated', case_ticket_id: ticket.id)
    expect(described_class.new(session).raise!).to eq(ticket)
  end

  it 'el caso sale en el idioma del portal de Dali aunque quien preguntó use otro' do
    ticket = I18n.with_locale(:en) { described_class.new(session_with(finding('x.y'))).raise! }
    expect(ticket.title).to start_with('Soporte · ')
  end

  it 'automático solo con una falla nuestra; si otra empresa ya la reportó, agrega una nota a su caso' do
    expect(described_class.new(session_with(finding('channel.email.imap_auth'))).automatic!).to be_nil
    expect(described_class.new(session_with(finding('system.queue.default.late', 'warn'))).automatic!).to be_nil
    expect(described_class.new(session_with(finding('system.mail.not_configured'))).automatic!).to be_nil

    first = described_class.new(session_with(finding('system.queue.stopped'))).automatic!
    expect(first.description).to include('Levantado solo')

    beta = create(:account, name: 'Beta')
    other = session_with(finding('system.queue.stopped'), account: beta, someone: create(:user, account: beta, name: 'Lu', email: 'lu@beta.test'))
    expect { expect(described_class.new(other).automatic!).to eq(first) }.not_to change(CaseTicket, :count)
    expect(other.reload.status).to eq('escalated')
  end

  it 'sin Tickets en la cuenta de Kontrolya no hay a dónde mandarlo' do
    kontrolya.disable_features!('case_management')
    expect(described_class.available?).to be(false)
    expect { described_class.new(session_with(finding('x.y'))).raise! }.to raise_error(ArgumentError, /Tickets/)
  end
end
