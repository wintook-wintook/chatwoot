require 'rails_helper'

RSpec.describe 'Api::V1::Accounts::ArticleFeedbacks (valoraciones del Centro de ayuda)', type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:portal) { create(:portal, slug: 'portal-valorado', account: account, config: { allowed_locales: %w[es] }) }
  let(:clear) { create(:article, portal: portal, account: account, author: admin, title: 'Artículo claro') }
  let(:confusing) { create(:article, portal: portal, account: account, author: admin, title: 'Artículo confuso') }
  let(:url) { "/api/v1/accounts/#{account.id}/portals/#{portal.slug}/article_feedbacks" }

  def feedback!(article, value, key, reason = nil)
    ArticleFeedback.create!(portal: portal, article: article, value: value, voter_key: key, reason: reason)
  end

  it 'junta 👍 y 👎 por artículo, los más 👎 primero, con los últimos motivos' do
    feedback!(clear, 'up', 'a1')
    feedback!(clear, 'up', 'a2')
    feedback!(confusing, 'down', 'a1', 'No dice dónde está el botón')
    feedback!(confusing, 'down', 'a2')
    feedback!(confusing, 'up', 'a3')

    get url, headers: admin.create_new_auth_token, as: :json
    rows = response.parsed_body['payload']
    expect(rows.map { |r| r['article']['title'] }).to eq(['Artículo confuso', 'Artículo claro'])
    expect(rows.first).to include('up' => 1, 'down' => 2)
    expect(rows.first['reasons'].pluck('text')).to eq(['No dice dónde está el botón'])
    expect(response.parsed_body['meta']).to eq('up' => 3, 'down' => 2)
  end

  it 'un agente que no es miembro del portal no lo ve' do
    get url, headers: agent.create_new_auth_token, as: :json
    expect(response).to have_http_status(:unauthorized)
  end
end
