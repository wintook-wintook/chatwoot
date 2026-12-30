require 'rails_helper'

# docs/soporte_niveles_ia_plan.md F0: la falla nuestra va en su propio caso y no se mezcla con lo que preguntó el cliente.
RSpec.describe Support::SystemFault do
  let(:kontrolya) { create(:account).tap { |a| a.enable_features!('case_management') } }
  let!(:admin) { create(:user, account: kontrolya, role: :administrator, name: 'Soporte Kontrolya', email: 'soporte@kontrolya.test') }
  let(:support_team) { create(:team, account: kontrolya, name: 'soporte') }
  let(:dev_team) { create(:team, account: kontrolya, name: 'desarrollo') }
  let(:acme) { create(:account, name: 'Acme') }
  let(:user) { create(:user, account: acme, name: 'Pedro', email: 'pedro@acme.test') }
  let(:contacts_error) { finding('system.server_error.contacts.show', 'fail', 'Falla del sistema al abrir contactos') }

  around { |example| I18n.with_locale(:es) { example.run } }

  before do
    [support_team, dev_team].each { |team| create(:team_member, team: team, user: admin) }
    settings = { case_type_id: CaseType.ensure_defaults_for(kontrolya).first.id, requester_id: admin.id, team_id: support_team.id,
                 fault_team_id: dev_team.id }
    create(:portal, slug: Assistant::GuidePublisher.portal_slug, account: kontrolya,
                    config: { default_locale: 'es', allowed_locales: %w[es], community: { case: settings } })
  end

  def finding(code, status = 'fail', title = 'Falla') = Support::Finding.new(code: code, status: status, title: title)

  def session_with(problem, *findings, someone: user)
    SupportSession.open!(account: someone.account_users.first.account, user: someone, problem: problem).tap do |session|
      session.record!(Support::Report.new(check: 'campaign', target: 'x', findings: findings))
    end
  end

  def automatic(session) = Support::Escalation.new(session).automatic!

  it 'tres problemas distintos con el mismo error nuestro: un caso de la falla y las tres revisiones siguen abiertas' do
    sessions = [session_with('la campaña no envía', finding('campaign.saved'), contacts_error),
                session_with('no me llegan mensajes', finding('channel.whatsapp.failed', 'warn'), contacts_error),
                session_with('campaña 797', finding('message.whatsapp.131049'), contacts_error)]
    tickets = sessions.map { |session| automatic(session) }

    expect(tickets.uniq.size).to eq(1)
    expect(tickets.first).to have_attributes(title: 'Falla nuestra · Falla del sistema al abrir contactos', ticket_kind: 'incident',
                                             team_id: dev_team.id)
    expect(sessions.map { |session| session.reload.status }.uniq).to eq(['open'])
    expect(tickets.first.case_events.where(event_type: :internal_note)).to be_empty

    own = Support::Escalation.new(sessions.first).raise!
    expect(own).to have_attributes(title: include('la campaña no envía'), team_id: support_team.id)
    expect(own).not_to eq(tickets.first)
  end

  it 'a otra persona le pasa lo mismo: una nota, una sola vez aunque vuelva a revisar' do
    ticket = automatic(session_with('a', finding('campaign.saved'), contacts_error))
    lu = create(:user, account: create(:account, name: 'Beta'), name: 'Lu', email: 'lu@beta.test')
    2.times { expect(automatic(session_with('b', finding('campaign.saved'), contacts_error, someone: lu))).to eq(ticket) }

    notes = ticket.reload.case_events.where(event_type: :internal_note).map { |event| event.payload['content'] }
    expect(notes).to eq(['También le pasa a Beta (Lu).'])
    expect(described_class.affected(ticket).pluck('user_id')).to eq([user.id, lu.id])
  end

  it 'cerrado el caso, si vuelve a pasar se abre otro' do
    ticket = automatic(session_with('a', finding('campaign.saved'), contacts_error))
    ticket.update!(status: :closed)
    expect(automatic(session_with('b', finding('campaign.saved'), contacts_error))).not_to eq(ticket)
  end

  it 'la revisión se cierra con ese caso solo si la falla es su problema' do
    queues = session_with('no salen mensajes', finding('system.queue.default.late'), finding('system.queue.low.late'))
    seen = session_with('no abre el contacto', finding('screen.contacts.show.server_error'), contacts_error)
    unrelated = session_with('no me llegan correos', contacts_error)
    expect { [queues, seen, unrelated].each { |session| automatic(session) } }.to change(CaseTicket, :count).by(2)
    expect([queues, seen, unrelated].map { |session| session.reload.status }).to eq(%w[escalated escalated open])
  end

  it 'la app de Meta mal configurada se reporta, pero no cierra la revisión: no explica que no lleguen mensajes' do
    alone = session_with('no me llegan mensajes', finding(described_class::META_APP))
    expect(automatic(alone)).to be_present
    expect(alone.reload.status).to eq('open')
    with_queue = session_with('no me llegan', finding(described_class::META_APP), finding('system.queue.default.late'))
    automatic(with_queue)
    expect(with_queue.reload.status).to eq('escalated')
  end

  it 'el investigador sabe de qué empresa es' do
    ticket = automatic(session_with('a', finding('campaign.saved'), contacts_error))
    expect(SupportInvestigation.company_of(ticket)).to eq(acme)
  end

  it 'sin agente ni equipo con gente, el caso se asigna al solicitante y lo dice' do
    TeamMember.where(team: [support_team, dev_team]).delete_all
    [automatic(session_with('a', finding('campaign.saved'), contacts_error)),
     Support::Escalation.new(session_with('b', finding('campaign.saved'))).raise!].each do |ticket|
      expect(ticket.reload.assignee).to eq(admin)
      expect(ticket.case_events.where(event_type: :internal_note).last.payload['content']).to include('Soporte Kontrolya')
    end
  end
end
