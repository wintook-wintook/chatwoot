require 'rails_helper'

# docs/agente_soporte_plan.md F0 y §7: la bitácora de cada problema y la memoria de soluciones entre empresas.
RSpec.describe SupportSession do
  let(:account_a) { create(:account) }
  let(:account_b) { create(:account) }
  let(:user) { create(:user, account: account_a) }
  let(:disconnected) do
    { code: 'channel.email.reauthorization_required', status: 'fail', title: 'El correo se desconectó',
      detail: 'Gmail rechaza la conexión desde el 19/12', action: 'Reconecta el correo.', where: 'Ajustes › Bandejas' }
  end

  def report(*findings, target: 'Correo soporte') = Support::Report.new(check: 'channel', target: target, findings: findings)

  def session_for(account, problem = 'no me llegan los correos')
    described_class.open!(account: account, user: account == account_a ? user : nil, problem: problem, source: 'portal')
  end

  it 'guarda cada revisión sin repetir hallazgos y toma el tema de la primera' do
    session = session_for(account_a)
    session.record!(report(disconnected, { code: 'channel.email.last_inbound', status: 'ok', title: 'Último correo hoy' }))
    session.record!(report(disconnected))

    expect(session.reload).to have_attributes(topic: 'channel', status: 'open')
    expect(session.checks.size).to eq(2)
    expect(session.findings.size).to eq(2)
    expect(session.problem_codes).to eq(['channel.email.reauthorization_required'])
  end

  it 'lo que le funcionó a una empresa se le sugiere a otra con el mismo problema, sin datos de la primera' do
    first = session_for(account_a)
    first.record!(report(disconnected))
    expect(first.suggestions).to be_empty

    first.resolve!(finding_code: 'channel.email.reauthorization_required')
    solution = first.reload.solution
    expect(solution).to have_attributes(source: 'catalog', status: 'approved', worked_count: 1,
                                        title: 'El correo se desconectó', steps: 'Reconecta el correo. (Ajustes › Bandejas)')
    expect(solution.steps).not_to include('19/12')

    second = session_for(account_b, 'no recibo correos')
    second.record!(report(disconnected, { code: 'channel.email.errors', status: 'warn', title: '3 errores' }, target: 'Ventas'))
    expect(second.suggestions).to eq([solution])
    expect(second.reload.suggested_solution_ids).to eq([solution.id])

    second.resolve!(solution: solution)
    expect(solution.reload).to have_attributes(worked_count: 2, accounts_count: 2)
  end

  it 'dos empresas que resuelven lo mismo con el «qué hacer» suman en UNA sola solución' do
    [account_a, account_b].each do |account|
      session = session_for(account)
      session.record!(report(disconnected))
      session.resolve!(finding_code: 'channel.email.reauthorization_required')
    end

    expect(SupportSolution.where(source: 'catalog').count).to eq(1)
    expect(SupportSolution.last).to have_attributes(worked_count: 2, accounts_count: 2)
  end

  it 'una solución que falla más de lo que funciona deja de sugerirse sola' do
    first = session_for(account_a)
    first.record!(report(disconnected))
    first.resolve!(finding_code: 'channel.email.reauthorization_required')
    solution = first.reload.solution

    2.times do
      other = session_for(create(:account))
      other.record!(report(disconnected))
      other.solution_failed!(solution)
    end

    expect(solution.reload).to have_attributes(status: 'review', failed_count: 2)
    other = session_for(account_b)
    other.record!(report(disconnected))
    expect(other.suggestions).to be_empty
  end

  it 'lo que cuenta el usuario queda por revisar, y solo un administrador de Kontrolya lo aprueba' do
    session = session_for(account_a)
    session.record!(report(disconnected))
    session.resolve!(note: 'Cambié la contraseña de aplicación de Gmail de ventas@miempresa.com')
    written = session.reload.solution

    expect(written).to have_attributes(source: 'written', status: 'pending')
    expect(Support::Solutions.suggest(topic: 'channel', codes: session.problem_codes)).to be_empty
    expect { written.approve!(by: user) }.to raise_error(ArgumentError, /administrador de Kontrolya/)

    kontrolya = create(:account)
    create(:portal, account: kontrolya, slug: Assistant::GuidePublisher.portal_slug, config: { allowed_locales: %w[es] })
    staff = create(:user, account: kontrolya, role: :administrator)
    written.approve!(by: staff, steps: 'Genera una contraseña de aplicación nueva en Google y ponla en la bandeja.')
    expect(written.reload).to have_attributes(status: 'approved', reviewed_by: staff)
    expect(Support::Solutions.suggest(topic: 'channel', codes: session.problem_codes)).to include(written)
  end

  it 'sin revisar no sugiere nada, y una revisión cerrada ya no cambia' do
    session = session_for(account_a)
    expect(session.suggestions).to be_empty

    session.unresolved!('no encontramos la causa')
    expect(session).to have_attributes(status: 'unresolved', resolution: 'no encontramos la causa')
    expect { session.resolve!(note: 'x') }.to raise_error(ArgumentError, /ya terminó/)
  end

  it 'aprender de un hallazgo sin «qué hacer» se niega' do
    session = session_for(account_a)
    session.record!(report({ code: 'channel.email.errors', status: 'warn', title: '3 errores' }))
    expect { session.resolve!(finding_code: 'channel.email.errors') }.to raise_error(ArgumentError, /qué hacer/)
  end
end
