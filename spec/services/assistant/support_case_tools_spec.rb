require 'rails_helper'

# docs/dali_fallas_conocidas_plan.md K2: Dali le dice a la segunda persona que esa falla ya la tenemos registrada, sin hablar de la primera.
RSpec.describe Assistant::SupportCaseTools do
  let(:kontrolya) { create(:account).tap { |a| a.enable_features!('case_management') } }
  let(:acme) { create(:account, name: 'Acme') }
  let(:beta) { create(:account, name: 'Beta') }
  let(:pedro) { person(acme, 'Pedro') }
  let(:lu) { person(beta, 'Lu') }
  let(:signature) { 'NoMethodError|app/services/x.rb|call|strip' }

  around { |example| I18n.with_locale(:es) { example.run } }

  before do
    person(kontrolya, 'Soporte')
    create(:portal, slug: Assistant::GuidePublisher.portal_slug, account: kontrolya, config: { default_locale: 'es', allowed_locales: %w[es] })
    allow(ActionMailer::Base).to receive(:delivery_method).and_return(:smtp)
    allow(Sidekiq::ProcessSet).to receive(:new).and_return([{ 'queues' => Support::Checks::System::QUEUES.keys }])
    allow(Sidekiq::Queue).to receive(:new).and_return(instance_double(Sidekiq::Queue, latency: 0, size: 0))
  end

  def person(account, name)
    create(:user, account: account, role: :administrator, name: name, email: "#{name.downcase}#{SecureRandom.hex(3)}@prueba.test")
  end

  # Lo que Dali recibe cuando `user` pregunta y la revisión de su agente da estos hallazgos.
  def ask(user, *findings, check: 'ai_agent')
    account = user.account_users.first.account
    tools = Assistant::Tools.new(account: account, user: user, grant: Access::Grant.for(user.account_users.first),
                                 zone: ActiveSupport::TimeZone['America/Mexico_City'])
    tools.turn = { question: 'no contesta' }
    report = Support::Report.new(check: check, target: 'Conversación 7', findings: findings)
    allow(tools).to receive(:support_run).and_return(report)
    tools.call('support_check', { 'checks' => [check] })[:result]
  end

  def offer(user, session)
    member = user.account_users.first
    tools = Assistant::Tools.new(account: member.account, user: user, grant: Access::Grant.for(member),
                                 zone: ActiveSupport::TimeZone['America/Mexico_City'])
    tools.call('support_offer_case', { 'session_id' => session.id })[:result]
  end

  def silent(status: 'fail', signature: self.signature)
    Support::TurnReview.finding('ours.internal_error', status, 'El sistema tuvo una falla', signature: signature,
                                                                                            action: 'Levanta un caso a soporte.')
  end

  def unanswered = Support::Finding.new(code: 'ai_agent.conversation.unanswered', status: 'warn', title: 'Sin respuesta')
  def server_error = Support::Finding.new(code: 'system.server_error.contacts.show', status: 'fail', title: 'Falla al abrir contactos')

  # La falla que el investigador comprobó con la primera persona.
  def registered(**meta)
    ticket = Support::Escalation.create_case(title: 'Falla nuestra', description: 'x')
    fault = { key: 'code.app/services/x.rb:12', signatures: [signature], affected: [{ account_id: acme.id, user_id: pedro.id }] }.merge(meta)
    ticket.update!(metadata: ticket.metadata.to_h.merge('support_fault' => fault.deep_stringify_keys))
    ticket
  end

  def fixed(at) = registered(fixed_at: at.iso8601).tap { |ticket| ticket.update!(status: :closed) }

  def row(last_at)
    SupportInternalError.create!(account: beta, source: 'agent_2', error_class: 'NoMethodError', message: "undefined method 'strip' for nil",
                                 frames: ['app/services/x.rb:31 call'], fingerprint: SecureRandom.hex(16), first_at: last_at, last_at: last_at)
  end

  it 'segunda persona, otra empresa: se suma, se le dice y no se menciona a la primera' do
    fault = registered
    result = nil
    expect { result = ask(lu, unanswered, silent) }.not_to change(CaseTicket, :count)

    expect(result[:auto_case]).to include(raised: true, known: true, tell_user: include('ya tenemos registrada'))
    expect(result.to_json).not_to match(/Acme|Pedro|\.rb|NoMethodError|signature|Levanta un caso/)
    expect(Support::SystemFault.affected(fault.reload).pluck('user_id')).to eq([pedro.id, lu.id])
    expect(SupportSession.find(result[:session_id])).to have_attributes(status: 'escalated', case_ticket: fault)
  end

  it 'confirmada: agrega qué hacer mientras' do
    registered(confirmed_at: 1.day.ago.iso8601, workaround: 'Manda el archivo a mano.')
    expect(ask(lu, silent)[:auto_case][:tell_user]).to include('ya tenemos registrada', 'Mientras queda: Manda el archivo a mano.')
  end

  it 'si no es una conocida, o es solo sospecha, no se dice ni se abre nada' do
    fault = registered
    [silent(signature: 'KeyError|app/services/x.rb|call'), silent(signature: nil), silent(status: 'warn', signature: nil)].each do |finding|
      result = ask(lu, finding)
      expect(result).not_to have_key(:auto_case)
      expect(result[:reports].first['findings'].first['action']).to include('Levanta un caso')
    end
    expect(Support::SystemFault.affected(fault.reload).size).to eq(1)
  end

  it 'ya corregida: pregunta si le sigue pasando, sin abrir ni sumarse' do
    row(3.days.ago)
    fault = fixed(2.days.ago)
    result = ask(lu, silent)
    date = fault.reload.metadata.dig('support_fault', 'fixed_at').to_time.in_time_zone('America/Mexico_City').strftime('%d/%m')
    expect(result[:auto_case]).to include(raised: false, known: true, tell_user: include("se corrigió el #{date}. ¿Te sigue pasando?"))
    expect(SupportSession.find(result[:session_id]).status).to eq('open')
    expect(Support::SystemFault.affected(fault).size).to eq(1)
  end

  it 'volvió a salir después de corregida: reabre ese caso y dice que la está viendo el equipo' do
    fault = fixed(2.days.ago)
    row(1.hour.ago)
    result = nil
    expect { result = ask(lu, silent) }.not_to change(CaseTicket, :count)
    expect(result[:auto_case]).to include(raised: true, tell_user: described_class::FAULT_KNOWN)
    expect(fault.reload.status).to eq('in_progress')
    expect(Support::KnownFault.new(fault).state).to eq('returned')
  end

  # K6: la persona contesta que sí le sigue pasando.
  it 'corregida y la persona dice que le sigue pasando: si volvió a salir se reabre ese caso; si no, se ofrece uno' do
    fault = fixed(2.days.ago)
    seen = row(3.days.ago)
    session = SupportSession.find(ask(lu, silent)[:session_id])
    expect(offer(lu, session)).to include(buttons: be_present)

    seen.update!(last_at: 1.minute.ago)
    expect { expect(offer(lu, session)).to include(already_raised: true, tell_user: described_class::FAULT_KNOWN) }.not_to change(CaseTicket, :count)
    expect(fault.reload.status).to eq('in_progress')
    expect(session.reload.case_ticket).to eq(fault)
  end

  it 'lo que ya se pasó al equipo no trae el consejo de levantar otro caso; lo demás sí' do
    ours = Support::Finding.new(code: 'system.server_error.contacts.show', status: 'fail', title: 'Falla', action: 'Si te urge, levanta un caso.')
    other = Support::Finding.new(code: 'channel.off', status: 'fail', title: 'Apagado', action: 'Préndelo.')
    actions = ask(lu, ours, other, check: 'system')[:reports].first['findings'].pluck('action')
    expect(actions).to eq([nil, 'Préndelo.'])
  end

  it 'dice en claro si la falla no se conocía' do
    registered
    expect(ask(lu, silent(signature: 'KeyError|app/services/x.rb|call'))[:known_fault]).to be(false)
    expect(ask(lu, silent)[:known_fault]).to be(true)
  end

  it 'corregida con el caso todavía abierto: pregunta si sigue; si volvió, se suma a ese mismo caso' do
    fault = registered(fixed_at: 2.days.ago.iso8601)
    seen = row(3.days.ago)
    expect(ask(lu, silent)[:auto_case]).to include(raised: false, tell_user: include('¿Te sigue pasando?'))
    seen.update!(last_at: 1.hour.ago)
    expect(ask(lu, silent)[:auto_case]).to include(raised: true, tell_user: described_class::FAULT_KNOWN)
    expect(Support::SystemFault.affected(fault.reload).size).to eq(2)
  end

  it 'un error del servidor: la primera vez es nueva; la segunda, conocida; corregido, no abre otro, y si vuelve reabre ese' do
    expect(ask(pedro, server_error, check: 'system')[:auto_case]).to eq(raised: true, tell_user: described_class::FAULT_NEW)
    expect(ask(lu, server_error, check: 'system')[:auto_case]).to include(known: true, tell_user: described_class::FAULT_KNOWN)

    fault = CaseTicket.last
    fault.update!(status: :closed, metadata: fault.metadata.deep_merge('support_fault' => { 'fixed_at' => 1.day.ago.iso8601 }))
    event = SupportErrorEvent.create!(account: beta, user: lu, http_method: 'GET', resource: 'contacts', action: 'show', status: 500,
                                      reason: 'server_error', last_at: 2.days.ago)
    expect { expect(ask(lu, server_error, check: 'system')[:auto_case]).to include(raised: false) }.not_to change(CaseTicket, :count)
    event.update!(last_at: 1.minute.ago)
    expect { ask(lu, server_error, check: 'system') }.not_to change(CaseTicket, :count)
    expect(fault.reload.status).to eq('in_progress')
  end
end
