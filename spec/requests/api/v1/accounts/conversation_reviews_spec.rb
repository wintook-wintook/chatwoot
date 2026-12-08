# frozen_string_literal: true

require 'rails_helper'

# Informes › Análisis de conversaciones: quien ve Mi negocio elige a cualquiera; los demás, solo lo suyo.
RSpec.describe 'Análisis de conversaciones por persona' do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:seller) { create(:user, account: account, role: :agent) }
  let(:base) { "/api/v1/accounts/#{account.id}/conversation_reviews" }

  before do
    seller_role = AccessRole.for_account(account).find { |r| r.key == 'seller' }
    account.account_users.find_by(user: seller).update!(access_role: seller_role)
    allow(CaseAiConfig).to receive(:for_account).and_return(instance_double(CaseAiConfig, active?: true))
    allow(Kontrolya::AiTrial).to receive(:available?).and_return(true)
    allow(Cases::Ai::SellerReview).to receive(:new).and_return(instance_double(Cases::Ai::SellerReview, review: { 'mode' => 'user' }))
    allow(Cases::Ai::TeamReview).to receive(:new).and_call_original
  end

  it 'el administrador ve a todos y puede comparar; el vendedor solo se ve a sí mismo' do
    get "#{base}/options", headers: admin.create_new_auth_token
    expect(response.parsed_body).to include('manager' => true)
    expect(response.parsed_body['people'].pluck('id')).to include(admin.id, seller.id)

    get "#{base}/options", headers: seller.create_new_auth_token
    expect(response.parsed_body).to include('manager' => false, 'people' => [{ 'id' => seller.id, 'name' => seller.available_name }])

    post base, params: { mode: 'user', user_id: seller.id }, headers: admin.create_new_auth_token, as: :json
    expect(response.parsed_body['analysis']).to eq('mode' => 'user')

    post base, params: { mode: 'user' }, headers: seller.create_new_auth_token, as: :json
    expect(response).to have_http_status(:ok)

    post base, params: { mode: 'user', user_id: admin.id }, headers: seller.create_new_auth_token, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
    post base, params: { mode: 'compare' }, headers: seller.create_new_auth_token, as: :json
    expect(response.parsed_body['error']).to include('tus propias')
  end
end
