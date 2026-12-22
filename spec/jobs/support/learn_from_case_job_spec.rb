require 'rails_helper'

# docs/agente_soporte_plan.md F12 (§7 «Casos pasados»): un caso de soporte resuelto deja su solución por revisar.
RSpec.describe Support::LearnFromCaseJob do
  let(:kontrolya) { create(:account).tap { |a| a.enable_features!('case_management') } }
  let(:agent) { create(:user, account: kontrolya, role: :administrator, email: 'soporte@kontrolya.test') }
  let(:company) { create(:account, name: 'Acme') }
  let(:ticket) do
    Cases::OrchestratorService.new(account: kontrolya).create_internal(requester: agent, title: 'Soporte · Acme',
                                                                       case_type_id: CaseType.ensure_defaults_for(kontrolya).first.id)
  end
  let!(:session) do
    SupportSession.open!(account: company, user: create(:user, account: company, email: 'pedro@acme.test'), problem: 'no sale la campaña').tap do |s|
      s.record!(Support::Report.new(check: 'campaign', findings: [Support::Finding.new(code: 'campaign.paused', status: 'warn', title: 'Pausada')]))
      s.escalate!(ticket)
    end
  end

  it 'al resolverse el caso, la última nota de soporte queda como solución por revisar, una sola vez' do
    ticket.add_internal_note!(content: 'También le pasa a Beta.') # del sistema: no cuenta
    ticket.add_internal_note!(content: 'Le quitamos la pausa a la campaña.', actor: agent)

    expect { ticket.update!(status: :resolved) }.to have_enqueued_job(described_class).with(ticket.id)
    expect { described_class.perform_now(ticket.id) }.to change(SupportSolution, :count).by(1)
    expect(SupportSolution.last).to have_attributes(status: 'pending', source: 'written', topic: 'campaign',
                                                    steps: 'Le quitamos la pausa a la campaña.', codes: ['campaign.paused'])
    expect(session.reload).to have_attributes(resolution: 'Le quitamos la pausa a la campaña.', solution_id: SupportSolution.last.id)

    expect { described_class.perform_now(ticket.id) }.not_to change(SupportSolution, :count)
  end

  it 'sin nota de soporte no aprende nada, y un caso que no es de soporte ni se encola' do
    ticket.update!(status: :resolved)
    expect { described_class.perform_now(ticket.id) }.not_to change(SupportSolution, :count)

    other = Cases::OrchestratorService.new(account: kontrolya).create_internal(requester: agent, title: 'Otro')
    expect { other.update!(status: :resolved) }.not_to have_enqueued_job(described_class)
  end
end
