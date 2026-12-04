# frozen_string_literal: true

require 'rails_helper'

# Portal de Dali en el teléfono: botones rápidos, dictado y el enlace de un solo uso del QR.
RSpec.describe 'Assistant portal API' do
  let(:account) { create(:account) }
  let(:admin)   { create(:user, account: account, role: :administrator) }
  let(:base)    { "/api/v1/accounts/#{account.id}/assistant" }

  it 'manda los botones rápidos según los permisos' do
    get base, headers: admin.create_new_auth_token, as: :json
    keys = response.parsed_body['shortcuts'].pluck('key')
    # Cuenta de antes (sin módulos guardados): tiene Venta en ruta; el Administrador ve lo de quien dirige.
    expect(keys).to eq(%w[today route_sales business analysis team collections contracts reply quote route meeting note sales])
    expect(response.parsed_body['shortcuts'].first).to include('label' => I18n.t('assistant.shortcuts.today.label'))
  end

  it 'un vendedor ve sus contratos pero no lo de quien dirige ni, con el módulo apagado, Venta en ruta' do
    Kontrolya::Modules.new(account).start_off!
    seller = create(:user, account: account, role: :agent)
    role = AccessRole.for_account(account).find { |r| r.key == 'seller' }
    account.account_users.find_by(user: seller).update!(access_role: role)
    get base, headers: seller.create_new_auth_token, as: :json
    expect(response.parsed_body['shortcuts'].pluck('key')).to eq(%w[today contracts reply quote route meeting note sales])
  end

  describe 'dictado' do
    let(:audio) { Rack::Test::UploadedFile.new(StringIO.new('RIFF....'), 'audio/webm', original_filename: 'dictado.webm') }

    it 'regresa el texto de la nota de voz' do
      allow_any_instance_of(Assistant::Transcriber).to receive(:call).and_return('agéndame una llamada mañana') # rubocop:disable RSpec/AnyInstance
      post "#{base}/transcribe", params: { audio: audio }, headers: admin.create_new_auth_token
      expect(response).to have_http_status(:ok)
      expect(response.parsed_body['text']).to eq('agéndame una llamada mañana')
    end

    it 'avisa si no se entendió' do
      allow_any_instance_of(Assistant::Transcriber).to receive(:call).and_return(nil) # rubocop:disable RSpec/AnyInstance
      post "#{base}/transcribe", params: { audio: audio }, headers: admin.create_new_auth_token
      expect(response).to have_http_status(:unprocessable_entity)
      expect(response.parsed_body['error']).to include('No se entendió')
    end

    it 'pide el audio' do
      post "#{base}/transcribe", headers: admin.create_new_auth_token
      expect(response).to have_http_status(:unprocessable_entity)
    end
  end

  it 'el enlace del QR entra firmado una sola vez y regresa a Dali de esta empresa' do
    post "#{base}/mobile_link", headers: admin.create_new_auth_token, as: :json
    url = response.parsed_body['url']
    query = Rack::Utils.parse_query(URI(url).query)
    expect(URI(url).path).to eq('/app/login')
    expect(query).to include('email' => admin.email, 'sso_account_id' => account.id.to_s, 'redirect' => 'dali')
    expect(response.parsed_body['expires_in']).to eq(300)

    post '/auth/sign_in', params: { email: admin.email, sso_auth_token: query['sso_auth_token'] }, as: :json
    expect(response).to have_http_status(:ok)
    expect(admin.valid_sso_auth_token?(query['sso_auth_token'])).to be(false)
  end

  it 'activa los avisos en este teléfono: suscripción para Dali y avisos de asignación y mensaje nuevo' do
    post "#{base}/push_subscription", params: { endpoint: 'https://push.example/abc', p256dh: 'k', auth: 'a' },
                                      headers: admin.create_new_auth_token, as: :json
    expect(response).to have_http_status(:ok)
    subscription = admin.notification_subscriptions.find_by(identifier: 'https://push.example/abc')
    expect(subscription.subscription_attributes).to include('dali' => true, 'p256dh' => 'k')
    setting = admin.notification_settings.find_by(account_id: account.id)
    expect(setting.push_conversation_assignment?).to be(true)
    expect(setting.push_assigned_conversation_new_message?).to be(true)
  end

  it 'sin sesión no hay enlace' do
    post "#{base}/mobile_link", as: :json
    expect(response).to have_http_status(:unauthorized)
  end
end
