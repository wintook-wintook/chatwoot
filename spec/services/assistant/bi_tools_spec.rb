# frozen_string_literal: true

require 'rails_helper'

# Dali — el Tablero de control: el dato suelto con el catálogo, los tableros, lo que no hay y aprobar propuestas.
RSpec.describe Assistant::BiTools do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:tools) do
    Assistant::Tools.new(account: account, user: admin, grant: Access::Grant.for(account.account_users.find_by(user: admin)), zone: Time.zone)
  end

  before { CaseTask.create!(account: account, title: 'Vencida', assignee: admin, requester: admin, due_at: 2.days.ago) }

  it 'contesta un dato con el catálogo y su tarjeta' do
    reply = tools.call('bi_ask', 'question' => 'tareas vencidas', 'who' => true)

    expect(reply[:result]).to include('value' => 1.0, 'text' => '1')
    expect(reply[:result]['rows'].first['label']).to eq('Vencida')
    expect(reply[:card][:title]).to include('Tareas vencidas')
  end

  it 'muestra un tablero con su semáforo y deja aprobar sus propuestas con una tarjeta' do
    board = account.bi_dashboards.create!(name: 'Operación', user: admin)
    indicator = board.bi_indicators.create!(title: 'Vencidas', spec: { 'metric' => 'tasks.overdue' })
    proposal = indicator.bi_interventions.create!(account: account, action: 'task', status: 'proposed', payload: { 'title' => 'Revisar' })

    shown = tools.call('bi_show_dashboard', 'name' => 'opera')
    expect(shown[:result][:indicators].first).to include(title: 'Vencidas', value: 1.0)
    expect(tools.call('bi_proposals', {})[:result][:proposals].first[:id]).to eq(proposal.id)

    card = tools.call('propose_bi_decision', 'intervention_id' => proposal.id, 'decision' => 'approve')
    expect(card[:proposal]['type']).to eq('bi_decision')
    done = Assistant::Executor.new(account: account, user: admin, grant: Access::Grant.for(nil), zone: Time.zone)
                              .call('bi_decision', card[:proposal]['payload'])
    expect(done['label']).to include('Revisar')
    expect(proposal.reload.status).to eq('done')
  end

  it 'lo que no hay queda anotado y «agrégalo» abre el Constructor' do
    tools.call('bi_report_gap', 'question' => 'compras por proveedor', 'case' => 'C', 'missing' => 'compras de CONTPAQi')
    expect(account.bi_requests.sole).to have_attributes(case_kind: 'C', source: 'dali')

    opened = tools.call('bi_add_indicator', 'request' => 'controlar la cartera')
    expect(opened[:navigate]).to include('constructor?tab=tableros&pedir=controlar')
  end
end
