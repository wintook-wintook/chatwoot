require 'rails_helper'

# IA de cortesía (2026-12-16): Integraciones › OpenAI, una vez por cuenta y solo el Administrador.
RSpec.describe 'IA de cortesía' do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:url) { "/api/v1/accounts/#{account.id}/ai_courtesy" }

  before do
    InstallationConfig.where(name: Kontrolya::AiTrial::KEY).first_or_create(value: '', locked: false)
                      .update!(value: Kontrolya::AiTrial.encrypt('sk-kontrolya-test'))
    GlobalConfig.clear_cache
  end

  after do
    InstallationConfig.where(name: Kontrolya::AiTrial::KEY).delete_all
    GlobalConfig.clear_cache
  end

  it 'el Administrador la ve disponible, la activa y la segunda vez ya no' do
    get url, headers: admin.create_new_auth_token, as: :json
    expect(response.parsed_body).to include('state' => 'available', 'offer' => true, 'days' => 16)

    post url, headers: admin.create_new_auth_token, as: :json
    expect(response).to have_http_status(:success)
    expect(response.parsed_body).to include('state' => 'active', 'days_left' => 16)

    post url, headers: admin.create_new_auth_token, as: :json
    expect(response).to have_http_status(:conflict)
    expect(response.parsed_body['error']).to be_present
  end

  it 'un agente no puede activarla' do
    post url, headers: agent.create_new_auth_token, as: :json
    expect(response).to have_http_status(:forbidden)
    expect(Kontrolya::AiCourtesy.used?(account.reload)).to be(false)
  end
end
