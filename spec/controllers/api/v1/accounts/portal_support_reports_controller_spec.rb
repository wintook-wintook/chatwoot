require 'rails_helper'

# docs/soporte_eficiente_plan.md F3: «Resultados» del Centro de ayuda de Dali.
RSpec.describe 'Api::V1::Accounts::PortalSupportReports', type: :request do
  let(:kontrolya) { create(:account) }
  let(:admin) { create(:user, account: kontrolya, role: :administrator, email: 'admin-r@example.com') }
  let(:agent) { create(:user, account: kontrolya, role: :agent, email: 'agent-r@example.com') }
  let(:portal) { create(:portal, slug: Assistant::GuidePublisher.portal_slug, account: kontrolya, config: { allowed_locales: %w[es] }) }
  let(:company) { create(:account, name: 'Acme') }

  def session(status, check: 'channel', code: nil, **attrs)
    SupportSession.open!(account: company, problem: 'no llegan').tap do |item|
      finding = code ? { code: code, status: 'fail', title: 'Se desconectó' } : { code: "#{check}.ok", status: 'ok', title: 'Bien' }
      item.record!(Support::Report.new(check: check, findings: [finding, finding]))
      item.update!(status: status, **attrs)
    end
  end

  def report(user, slug: portal.slug, days: 30)
    get "/api/v1/accounts/#{kontrolya.id}/portals/#{slug}/support_report", params: { days: days }, headers: user.create_new_auth_token
    response.parsed_body if response.successful?
  end

  it 'cuenta cómo terminaron, sin causa, por tema y las que falta resolver con su plática' do
    session('resolved', code: 'channel.x')
    session('open', code: 'channel.x.overview')
    still = session('escalated', code: 'channel.x', still_failing_count: 2)
    lost = session('unconfirmed', check: 'campaign')
    session('resolved', code: 'channel.x', created_at: 40.days.ago)
    chat = portal.portal_chats.create!(account: kontrolya, visitor_key: 'u1')
    chat.messages.create!(role: 'assistant', content: 'x', support_session: lost)

    body = report(admin)
    expect(body['totals']).to include('total' => 4, 'resolved' => 1, 'escalated' => 1, 'unconfirmed' => 1, 'open' => 1, 'no_cause' => 1,
                                      'still_failing' => 1)
    expect(body['topics'].first).to include('topic' => 'campaign', 'no_cause' => 1)
    expect(body['causes']).to eq([{ 'code' => 'channel.x', 'title' => 'Se desconectó', 'count' => 2 }])
    expect(body['pending'].pluck('id')).to eq([lost.id, still.id])
    expect(body['pending'].first).to include('account' => 'Acme', 'chat_id' => chat.id)
    expect(report(admin, days: 90)['totals']['total']).to eq(5)
  end

  it 'solo un administrador de Kontrolya, y solo en el portal de Dali' do
    report(agent)
    expect(response).to have_http_status(:forbidden)
    report(admin, slug: create(:portal, slug: 'otro', account: kontrolya, config: { allowed_locales: %w[es] }).slug)
    expect(response).to have_http_status(:forbidden)
  end
end
