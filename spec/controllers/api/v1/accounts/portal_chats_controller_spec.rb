require 'rails_helper'

# docs/soporte_eficiente_plan.md E3: las pláticas del chat para el equipo que modera el portal.
RSpec.describe 'Api::V1::Accounts::PortalChats (pláticas del chat del Centro de ayuda)', type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:portal) { create(:portal, slug: 'portal-platicas', account: account, config: { allowed_locales: %w[es] }) }
  let(:acme) { create(:account, name: 'Acme') }
  let(:ticket) do
    account.enable_features!('case_management')
    Cases::OrchestratorService.new(account: account).create_internal(
      requester: create(:user, account: account), title: 'Caso', description: 'x', priority: 'medium',
      case_type_id: CaseType.ensure_defaults_for(account).first.id
    )
  end
  let(:url) { "/api/v1/accounts/#{account.id}/portals/#{portal.slug}/chats" }
  let!(:laura) { chat!('Laura Méndez', '¿Cómo timbro?', at: 5.days.ago, answered: false) }
  let!(:pedro) { chat!('Pedro Ruiz', 'Mi canal falla', at: 1.day.ago, answered: true, rating: 'down', reason: 'nada', support_account: acme) }

  def chat!(name, question, at:, **answer)
    chat = PortalChat.create!(portal: portal, visitor_key: name, author_name: name, author_email: "#{name[0]}@example.com",
                              title: question, last_message_at: at)
    chat.messages.create!(role: 'user', content: question, support_account: answer[:support_account])
    chat.messages.create!({ role: 'assistant', content: 'Respuesta' }.merge(answer))
    chat
  end

  def listed(user: admin, **params)
    get url, params: params, headers: user.create_new_auth_token
    response.parsed_body['payload']&.pluck('id')
  end

  it 'lista la más reciente primero, con su empresa y resultado, aunque la persona la haya quitado' do
    laura.update!(hidden_at: Time.current)
    expect(listed).to eq([pedro.id, laura.id])
    expect(response.parsed_body['payload'].first).to include('author_name' => 'Pedro Ruiz', 'companies' => ['Acme'], 'results' => ['down'])
    expect(response.parsed_body['meta']).to eq('total' => 2, 'per_page' => 25)
  end

  it 'busca por persona, empresa y texto, y filtra por resultado y fecha' do
    expect(listed(q: 'laura')).to eq([laura.id])
    expect(listed(q: 'acme')).to eq([pedro.id])
    expect(listed(q: 'timbro')).to eq([laura.id])
    expect(listed(q: '%')).to eq([])
    expect(listed(result: 'unanswered')).to eq([laura.id])
    expect(listed(result: 'case')).to eq([])
    expect([listed(from: 2.days.ago.to_i), listed(to: 2.days.ago.to_i)]).to eq([[pedro.id], [laura.id]])
  end

  it 'la abre completa, con el caso y lo que encontró la revisión (una sola vez)' do
    session = SupportSession.create!(account: acme, problem: 'Ventas: no envía', source: 'portal',
                                     findings: [{ 'status' => 'fail', 'title' => 'Token vencido', 'code' => 'channel.token' }])
    pedro.messages.last.update!(support_session: session, case_ticket: ticket)
    pedro.messages.create!(role: 'assistant', content: 'Otra', support_session: session)
    get "#{url}/#{pedro.id}", headers: admin.create_new_auth_token
    messages = response.parsed_body['messages']
    expect(messages.pluck('content')).to eq(['Mi canal falla', 'Respuesta', 'Otra'])
    expect(messages[1]).to include('reason' => 'nada', 'company_name' => 'Acme', 'case_ticket' => include('id' => ticket.id))
    expect(messages[1]['session']).to include('problem' => 'Ventas: no envía', 'findings' => ['Token vencido'])
    expect(messages[2]['session']).to be_nil
    expect(listed(result: 'case')).to eq([pedro.id])
  end

  it 'ni un agente sin permiso ni la plática de otro portal' do
    listed(user: create(:user, account: account, role: :agent))
    expect(response).to have_http_status(:unauthorized)

    other = PortalChat.create!(portal: create(:portal, slug: 'ajeno'), visitor_key: 'x', last_message_at: Time.current)
    get "#{url}/#{other.id}", headers: admin.create_new_auth_token
    expect(response).to have_http_status(:not_found)
    expect(listed).not_to include(other.id)
  end

  it 'un miembro del portal sí las ve' do
    agent = create(:user, account: account, role: :agent)
    portal.members << agent
    expect(listed(user: agent).size).to eq(2)
  end
end
