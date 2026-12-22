require 'rails_helper'

# docs/agente_soporte_plan.md F8: Dali revisa «algo no me funciona» y aprende lo que funcionó.
RSpec.describe Assistant::SupportTools do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:tools) do
    Assistant::Tools.new(account: account, user: admin, grant: Access::Grant.for(account.account_users.find_by(user: admin)),
                         zone: ActiveSupport::TimeZone['America/Mexico_City']).tap { |t| t.turn = { question: 'no me llegan los mensajes' } }
  end

  def run(name, args) = tools.call(name, args)

  before do
    create(:inbox, account: account, name: 'Ventas')
    allow(Sidekiq::ProcessSet).to receive(:new).and_return([{ 'queues' => Support::Checks::System::QUEUES.keys }])
    allow(Sidekiq::Queue).to receive(:new).and_return(instance_double(Sidekiq::Queue, latency: 0, size: 0))
    allow(ActionMailer::Base).to receive(:delivery_method).and_return(:smtp)
  end

  it 'está entre las funciones de Dali, y «no me llega…» ya no obliga a buscar guías' do
    names = Assistant::Tools.definitions.map { |definition| definition.dig(:function, :name) }
    expect(names).to include('support_check', 'support_try_record', 'support_close')
    expect(tools.tool_choice).to eq('auto')
  end

  it 'revisa, abre la sesión con lo que escribió, la reusa y sugiere revisar a fondo la que tiene problema' do
    allow_any_instance_of(Channel::Email).to receive(:reauthorization_required?).and_return(true) # rubocop:disable RSpec/AnyInstance
    create(:channel_email, account: account) # una bandeja que pide reconectar
    outcome = run('support_check', { 'checks' => %w[channel system bogus] })

    session = SupportSession.find(outcome[:result][:session_id])
    expect(session).to have_attributes(problem: 'no me llegan los mensajes', topic: 'channel', user: admin, source: 'panel')
    expect(outcome[:result][:reports].pluck('check')).to eq(%w[channel system])
    expect(outcome[:suggestions].first).to start_with('Revisa a fondo «')

    again = run('support_check', { 'checks' => ['channel'], 'inbox' => 'ventas', 'session_id' => session.id })
    expect(again[:result][:session_id]).to eq(session.id)
    expect(again[:result][:reports].first['target']).to eq('Ventas')
  end

  it 'una revisión que se niega no tumba a las demás' do
    outcome = run('support_check', { 'checks' => %w[channel system], 'inbox' => 'No existe' })
    expect(outcome[:result][:reports]).to all(include('check' => be_present))
    expect(outcome[:result][:reports].first).to eq('check' => 'channel', 'error' => 'No encontré la bandeja «No existe» entre las tuyas.')
  end

  it 'lo que funcionó se aprende y a la siguiente empresa se le sugiere' do
    first = run('support_check', { 'checks' => ['screen'] })[:result][:session_id]
    rejected = Support::Finding.new(code: 'channel.email.imap_auth', status: 'fail', title: 'Contraseña rechazada',
                                    action: 'Usa una contraseña de aplicación.')
    SupportSession.find(first).record!(Support::Report.new(check: 'channel', findings: [rejected]))
    expect(run('support_close', { 'session_id' => first, 'outcome' => 'worked', 'finding_code' => 'channel.email.imap_auth' })[:result])
      .to eq(ok: true, status: 'resolved')
    solution = SupportSolution.last
    expect(solution).to have_attributes(source: 'catalog', status: 'approved')

    other = SupportSession.open!(account: create(:account), problem: 'no llegan correos', topic: 'screen')
    other.record!(Support::Report.new(check: 'channel',
                                      findings: [Support::Finding.new(code: 'channel.email.imap_auth',
                                                                      status: 'fail', title: 'x')]))
    expect(other.suggestions.map(&:id)).to eq([solution.id])
  end

  it 'la sugerida que no sirvió y el que ya no quiere seguir' do
    session_id = run('support_check', { 'checks' => ['screen'] })[:result][:session_id]
    session = SupportSession.find(session_id)
    solution = SupportSolution.create!(topic: 'screen', signature: 'screen|x', codes: ['x'], title: 'Algo', steps: 'Pasos', source: 'catalog',
                                       status: 'approved')
    session.update!(suggested_solution_ids: [solution.id])

    run('support_close', { 'session_id' => session_id, 'outcome' => 'not_worked', 'solution_id' => solution.id })
    expect(solution.reload.failed_count).to eq(1)
    expect(session.reload.status).to eq('open')

    run('support_close', { 'session_id' => session_id, 'outcome' => 'gave_up', 'note' => 'luego veo' })
    expect(session.reload).to have_attributes(status: 'unresolved', resolution: 'luego veo')
    expect(run('support_close', { 'session_id' => session_id, 'outcome' => 'gave_up' })[:result][:error]).to include('ya terminó')
  end

  it 'probar a guardar sin guardar' do
    create(:contact, account: account, email: 'ya@existe.com')
    outcome = run('support_try_record', { 'kind' => 'contact', 'fields' => { 'name' => 'Ana', 'email' => 'ya@existe.com' } })
    expect(outcome[:result][:report]['findings'].first['status']).to eq('fail')
    expect(Contact.where(email: 'ya@existe.com').count).to eq(1)
  end
end
