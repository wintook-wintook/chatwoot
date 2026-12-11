# frozen_string_literal: true

require 'rails_helper'

# Tablero de control — la vigilancia: avisar o proponer una tarea al ponerse en rojo, sin ruido.
RSpec.describe Bi::Controls::Check do
  let(:account) { create(:account) }
  let(:admin)   { create(:user, account: account, role: :administrator, name: 'Dueña') }
  let(:board)   { account.bi_dashboards.create!(name: 'Operación', user: admin) }
  let(:control) { { 'mode' => 'goal', 'goal' => { 'source' => 'fixed', 'value' => 1 }, 'actions' => { 'red' => 'task' } } }
  let(:indicator) do
    board.bi_indicators.create!(title: 'Tareas vencidas', spec: { 'metric' => 'tasks.overdue' }, control: control)
  end

  before do
    3.times { |i| CaseTask.create!(account: account, title: "Vencida #{i}", assignee: admin, requester: admin, due_at: 3.days.ago) }
  end

  it 'aprendiendo no avisa ni propone' do
    expect(indicator.state).to eq('learning')

    described_class.new(indicator).call

    expect(indicator.reload.last_color).to eq('red')
    expect(indicator.bi_interventions).to be_empty
    expect(indicator.bi_indicator_checks.last.fired).to be(false)
  end

  it 'en rojo propone una tarea con la lista; al aprobarla se crea, y no repite el aviso del mismo color' do
    indicator.update!(state: 'active', learning_until: nil)

    expect { described_class.new(indicator).call }.to change(Notification, :count).by(1)
    proposal = indicator.bi_interventions.last
    expect(proposal).to have_attributes(action: 'task', status: 'proposed', color: 'red')
    expect(proposal.payload['description']).to include('Vencida 0')

    expect { described_class.new(indicator.reload).call }.not_to change(BiIntervention, :count)

    task = Bi::Interventions.approve!(proposal, admin)
    expect(task).to have_attributes(title: proposal.payload['title'], assignee_id: admin.id)
    expect(proposal.reload.status).to eq('done')
    expect { Bi::Interventions.approve!(proposal, admin) }.to raise_error(Bi::Interventions::Refused)
  end

  it 'la plantilla crea el tablero con lo que la cuenta tiene, todo aprendiendo' do
    ctx = Bi::Context.for(account, admin)
    created = Bi::Templates.apply!(ctx, 'service')

    expect(created.bi_indicators.size).to eq(4)
    expect(created.bi_indicators.with_control.pluck(:state).uniq).to eq(['learning'])
    expect(created.bi_indicators.where(control: nil).pluck(:state).uniq).to eq(['informative'])
  end
end
