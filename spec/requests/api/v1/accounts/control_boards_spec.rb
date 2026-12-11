# frozen_string_literal: true

require 'rails_helper'

# Tablero de control (BI1) — Informes › Tableros de control y Constructor › Tableros: el Administrador arma; cada quien
# ve los números que su rol le deja.
RSpec.describe 'Control boards API' do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:base) { "/api/v1/accounts/#{account.id}" }

  def call(method, path, user, params = {})
    public_send(method, "#{base}/#{path}", params: params, headers: user.create_new_auth_token, as: :json)
  end

  before do
    2.times { |i| CaseTask.create!(account: account, title: "Vencida #{i}", assignee: admin, requester: admin, due_at: 2.days.ago) }
  end

  it 'el Administrador crea un tablero con una plantilla y lo ve generado, por áreas y con su semáforo' do
    call(:post, 'control_boards', admin, template_key: 'service')
    expect(response).to have_http_status(:ok)
    board_id = response.parsed_body['id']

    call(:get, "control_boards/#{board_id}", admin)
    body = response.parsed_body
    expect(body['areas'].pluck('key')).to eq(['operation'])
    overdue = body['areas'].first['indicators'].find { |c| c['metric']['key'] == 'tasks.overdue' }
    expect(overdue).to include('chart' => 'number', 'state' => 'learning')
    expect(overdue.dig('result', 'value')).to eq(2.0)
    expect(BiDashboard.find(board_id).stats['opens'].values.sum).to eq(1)
  end

  it 'el agente ve el tablero compartido, no lo puede cambiar y exporta a Excel' do
    board = account.bi_dashboards.create!(name: 'Equipo', user: admin)
    board.bi_indicators.create!(title: 'Vencidas', spec: { 'metric' => 'tasks.overdue' })

    call(:get, 'control_boards', agent)
    expect(response.parsed_body['boards'].pluck('name')).to eq(['Equipo'])
    expect(response.parsed_body).not_to have_key('templates')

    call(:post, 'control_boards', agent, name: 'Mío')
    expect(response).to have_http_status(:forbidden)

    get "#{base}/control_boards/#{board.id}/export", headers: agent.create_new_auth_token
    expect(response).to have_http_status(:ok)
    expect(response.body[0, 2]).to eq('PK')
  end

  it 'al agente no le salen los indicadores que su rol no le deja ver (Cobranza); al Administrador sí' do
    board = account.bi_dashboards.create!(name: 'Mixto', user: admin)
    board.bi_indicators.create!(title: 'Vencidas', spec: { 'metric' => 'tasks.overdue' })
    board.bi_indicators.create!(title: 'Cartera', spec: { 'metric' => 'collections.overdue_amount' })

    call(:get, "control_boards/#{board.id}", agent)
    cards = response.parsed_body['sections'].flat_map { |s| s['indicators'] }
    expect(cards.pluck('title')).to eq(['Vencidas'])

    call(:get, "control_boards/#{board.id}", admin)
    expect(response.parsed_body['areas'].flat_map { |a| a['indicators'] }.pluck('title')).to contain_exactly('Vencidas', 'Cartera')
  end

  it 'un tablero privado no lo ve otro' do
    board = account.bi_dashboards.create!(name: 'Privado', user: admin, shared: 'private')
    call(:get, "control_boards/#{board.id}", agent)
    expect(response).to have_http_status(:not_found)
  end

  it 'la vista previa y el detalle traen tendencia, desgloses, quién y cómo se calculó' do
    call(:post, 'control_board_indicators/preview', admin,
         spec: { metric: 'tasks.overdue' }, control: { mode: 'goal', goal: { source: 'fixed', value: 1 } })
    body = response.parsed_body
    expect(body['result']['rows'].size).to eq(2)
    expect(body['breakdowns'].keys).to eq(['seller'])
    expect(body['evaluation']['color']).to eq('red')
    expect(body['result']['how']['formula']).to be_present
  end

  it 'aprobar una propuesta crea la tarea; el agente no puede decidir' do
    board = account.bi_dashboards.create!(name: 'Ops', user: admin)
    indicator = board.bi_indicators.create!(title: 'Vencidas', spec: { 'metric' => 'tasks.overdue' })
    proposal = indicator.bi_interventions.create!(account: account, action: 'task', status: 'proposed',
                                                  payload: { 'title' => 'Revisar vencidas', 'assignee_id' => agent.id, 'due_days' => 1 })

    call(:post, "bi_interventions/#{proposal.id}/approve", agent)
    expect(response).to have_http_status(:forbidden)

    expect { call(:post, "bi_interventions/#{proposal.id}/approve", admin) }.to change(CaseTask, :count).by(1)
    expect(CaseTask.last).to have_attributes(title: 'Revisar vencidas', assignee_id: agent.id)
  end

  it 'el Constructor › Tableros: el indicador en prueba se ajusta a mano y se guarda en un tablero nuevo' do
    call(:patch, 'control_board_builder/draft', admin,
         draft: { title: 'Vencidas', spec: { metric: 'tasks.overdue' }, control: { mode: 'goal', goal: { source: 'fixed', value: 5 } },
                  companion_spec: { metric: 'tasks.completed' } })
    expect(response.parsed_body['preview']['result']['value']).to eq(2.0)
    expect(response.parsed_body['templates'].pluck('key')).to include('service')

    call(:post, 'control_board_builder/save', admin, new_dashboard_name: 'Operación', section: 'hoy')
    board = account.bi_dashboards.find_by(name: 'Operación')
    expect(board.bi_indicators.sole).to have_attributes(title: 'Vencidas', state: 'learning', section: 'hoy',
                                                        companion_spec: { 'metric' => 'tasks.completed' })
    expect(response.parsed_body['draft']).to be_nil

    call(:get, 'control_board_builder', agent)
    expect(response).to have_http_status(:forbidden)
  end

  it 'el Constructor › Tableros: la plantilla es un borrador; se guarda con lo que quedó y el tablero se edita ahí' do
    call(:get, 'control_board_builder', admin)
    template = response.parsed_body['templates'].find { |t| t['key'] == 'service' }
    items = template['indicators']
    expect(items.first).to include('title', 'spec', 'control')
    expect(account.bi_dashboards.count).to eq(0)

    kept = items.first.merge('control' => { 'mode' => 'goal', 'goal' => { 'source' => 'fixed', 'value' => 1 } })
    extra = { 'title' => 'Prohibida', 'spec' => { 'metric' => 'no.existe' } }
    call(:post, 'control_boards', admin, name: 'Mi servicio', template_key: 'service', indicators: [kept, extra])
    board = account.bi_dashboards.find(response.parsed_body['id'])
    expect(board).to have_attributes(name: 'Mi servicio', template_key: 'service')
    expect(board.bi_indicators.sole).to have_attributes(title: kept['title'], control: kept['control'])

    call(:get, 'control_board_builder', admin)
    saved = response.parsed_body['boards'].find { |b| b['id'] == board.id }
    expect(saved['indicators'].pluck('title')).to eq([kept['title']])

    call(:get, 'control_boards', admin)
    expect(response.parsed_body).not_to have_key('templates')
  end

  it 'el acomodo: secciones propias, «Lo principal» y tamaño; el tablero sale así en Informes' do
    call(:post, 'control_boards', admin, template_key: 'service')
    board = account.bi_dashboards.find(response.parsed_body['id'])
    first, second, *rest = board.bi_indicators.to_a
    expect(response.parsed_body['sections']).to eq([])

    call(:get, "control_boards/#{board.id}", admin)
    expect(response.parsed_body['sections'].pluck('area')).to eq(['operation'])

    items = [{ id: second.id, section: 'hoy', pinned: true, size: 'small' }, { id: first.id, section: 'hoy', size: 'large' }] +
            rest.map { |i| { id: i.id, section: 'equipo' } }
    call(:patch, "control_boards/#{board.id}/layout", admin, sections: [{ key: 'hoy', name: 'Lo de hoy' }, { key: 'equipo', name: 'Equipo' }],
                                                             items: items)
    expect(first.reload).to have_attributes(section: 'hoy', size: 'large', pinned: false, position: 1)

    call(:get, "control_boards/#{board.id}", admin)
    body = response.parsed_body
    expect(body['principal'].pluck('id')).to eq([second.id])
    expect(body['sections'].map { |s| [s['name'], s['indicators'].pluck('id')] })
      .to eq([['Lo de hoy', [first.id]], ['Equipo', rest.map(&:id)]])
    expect(body['sections'].first['indicators'].first['size']).to eq('large')

    call(:patch, "control_boards/#{board.id}/layout", agent, sections: [], items: [])
    expect(response).to have_http_status(:forbidden)
  end

  it 'sin el módulo no hay tableros' do
    allow_any_instance_of(Account).to receive(:capability?).and_call_original # rubocop:disable RSpec/AnyInstance
    allow_any_instance_of(Account).to receive(:capability?).with(:control_board).and_return(false) # rubocop:disable RSpec/AnyInstance

    call(:get, 'control_boards', admin)
    expect(response).to have_http_status(:forbidden)
  end
end
