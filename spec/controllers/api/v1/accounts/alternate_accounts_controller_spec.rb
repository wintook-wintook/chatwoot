# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Cuentas alternas API', type: :request do
  let(:principal) { create(:account) }
  let(:admin) { create(:user, account: principal, role: :administrator) }
  let(:agent) { create(:user, account: principal, role: :agent) }

  it 'el Administrador crea una alterna y el agente permitido entra escogiendo su rol' do
    post "/api/v1/accounts/#{principal.id}/alternate_accounts", params: { name: 'Demo', user_ids: [agent.id] },
                                                                headers: admin.create_new_auth_token, as: :json
    expect(response).to have_http_status(:success)
    alternate_id = response.parsed_body.dig('alternate_account', 'id')

    get "/api/v1/accounts/#{principal.id}/alternate_accounts", headers: agent.create_new_auth_token, as: :json
    expect(response.parsed_body['can_manage']).to be(false)
    expect(response.parsed_body['alternate_accounts'].pluck('id')).to eq([alternate_id])

    get "/api/v1/accounts/#{alternate_id}/alternate_entry", headers: agent.create_new_auth_token, as: :json
    expect(response.parsed_body['roles']).not_to include('administrator')

    post "/api/v1/accounts/#{alternate_id}/alternate_entry", params: { role: 'seller' }, headers: agent.create_new_auth_token, as: :json
    expect(response).to have_http_status(:success)
    expect(response.parsed_body['role']).to eq('seller')
  end

  it 'quien no es Administrador no crea alternas' do
    post "/api/v1/accounts/#{principal.id}/alternate_accounts", params: { name: 'Demo' }, headers: agent.create_new_auth_token, as: :json

    expect(response).to have_http_status(:unprocessable_entity)
  end

  it 'al iniciar sesión la cuenta activa es la principal aunque lo último fuera la alterna' do
    alternate = Alternates::Manager.new(principal, admin).create!(name: 'Demo')
    alternate.account_users.find_by(user_id: admin.id).update!(active_at: Time.current)
    principal.account_users.find_by(user_id: admin.id).update!(active_at: 1.day.ago)

    get '/api/v1/profile', headers: admin.create_new_auth_token, as: :json

    expect(response.parsed_body['account_id']).to eq(principal.id)
    expect(response.parsed_body['accounts'].find { |a| a['id'] == alternate.id }['parent_account_id']).to eq(principal.id)
  end

  it 'en una alterna no se agrega una tercera bandeja' do
    alternate = Alternates::Manager.new(principal, admin).create!(name: 'Demo')
    create_list(:inbox, 2, account: alternate)

    post "/api/v1/accounts/#{alternate.id}/inboxes", params: { name: 'Otra', channel: { type: 'web_widget', website_url: 'https://x.com' } },
                                                     headers: admin.create_new_auth_token, as: :json

    expect(response).to have_http_status(:payment_required)
  end
end
