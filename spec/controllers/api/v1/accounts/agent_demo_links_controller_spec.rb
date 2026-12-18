# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Ligas de prueba de agentes API', type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:agent_user) { create(:user, account: account, role: :agent) }
  let(:inbox) { create(:channel_email, account: account).inbox }
  let(:agent) do
    Motor2::Functions::Form.new(account, { kind: 'prospects', name: 'Prospectos', enabled: true, inbox_ids: [inbox.id], settings: {} },
                                user: admin).save
  end

  it 'el Administrador crea una liga con los días que escoge, la alarga y la apaga' do
    post "/api/v1/accounts/#{account.id}/agent_demo_links", params: { agent_id: agent.id, days: 10, name: 'Para Taller Pérez' },
                                                            headers: admin.create_new_auth_token, as: :json
    expect(response).to have_http_status(:created)
    link = response.parsed_body['link']
    expect(Time.zone.parse(link['expires_at']).to_date).to eq(10.days.from_now.to_date)
    expect(link['url']).to end_with("/prueba/#{AgentDemoLink.last.token}")

    patch "/api/v1/accounts/#{account.id}/agent_demo_links/#{link['id']}", params: { days: 30 }, headers: admin.create_new_auth_token, as: :json
    expect(Time.zone.parse(response.parsed_body.dig('link', 'expires_at')).to_date).to eq(30.days.from_now.to_date)

    patch "/api/v1/accounts/#{account.id}/agent_demo_links/#{link['id']}", params: { active: false }, headers: admin.create_new_auth_token,
                                                                           as: :json
    expect(response.parsed_body.dig('link', 'usable')).to be(false)

    get "/api/v1/accounts/#{account.id}/agent_demo_links", params: { agent_id: agent.id }, headers: admin.create_new_auth_token
    expect(response.parsed_body['links'].size).to eq(1)
  end

  it 'pide días de vigencia válidos' do
    post "/api/v1/accounts/#{account.id}/agent_demo_links", params: { agent_id: agent.id, days: 0 }, headers: admin.create_new_auth_token, as: :json

    expect(response).to have_http_status(:unprocessable_entity)
  end

  it 'quien no es Administrador no comparte agentes' do
    post "/api/v1/accounts/#{account.id}/agent_demo_links", params: { agent_id: agent.id, days: 7 }, headers: agent_user.create_new_auth_token,
                                                            as: :json

    expect(response).to have_http_status(:forbidden)
  end
end
