require 'rails_helper'

RSpec.describe 'Super Admin Application Config API', type: :request do
  let(:super_admin) { create(:super_admin) }

  describe 'GET /super_admin/app_config' do
    context 'when it is an unauthenticated super admin' do
      it 'returns unauthorized' do
        get '/super_admin/app_config'
        expect(response).to have_http_status(:redirect)
      end
    end

    context 'when it is an authenticated super admin' do
      let!(:config) { create(:installation_config, { name: 'FB_APP_ID', value: 'TESTVALUE' }) }

      it 'shows the app_config page' do
        sign_in(super_admin, scope: :super_admin)
        get '/super_admin/app_config?config=facebook'
        expect(response).to have_http_status(:success)
        expect(response.body).to include(config.value)
      end
    end
  end

  describe 'POST /super_admin/app_config' do
    context 'when it is an unauthenticated super admin' do
      it 'returns unauthorized' do
        post '/super_admin/app_config', params: { app_config: { TESTKEY: 'TESTVALUE' } }
        expect(response).to have_http_status(:redirect)
      end
    end

    context 'when it is an aunthenticated super admin' do
      it 'shows the app_config page' do
        sign_in(super_admin, scope: :super_admin)
        post '/super_admin/app_config?config=facebook', params: { app_config: { FB_APP_ID: 'FB_APP_ID' } }

        expect(response).to have_http_status(:found)
        expect(response).to redirect_to(super_admin_settings_path)

        config = GlobalConfig.get('FB_APP_ID')
        expect(config['FB_APP_ID']).to eq('FB_APP_ID')
      end

      it 'elige el modelo de Dali Soporte de una lista; uno que no está en ella no se usa' do
        option = ConfigLoader.new.general_configs.find { |config| config['name'] == 'SUPPORT_CHAT_MODEL' }
        expect(option).to include('type' => 'select', 'options' => PortalCommunity::SupportAnswer::MODELS)

        sign_in(super_admin, scope: :super_admin)
        post '/super_admin/app_config?config=support_chat', params: { app_config: { SUPPORT_CHAT_MODEL: 'gpt-6.2-sol' } }
        expect(PortalCommunity::SupportAnswer.chosen_model).to eq('gpt-6.2-sol')

        sign_in(super_admin, scope: :super_admin)
        post '/super_admin/app_config?config=support_chat', params: { app_config: { SUPPORT_CHAT_MODEL: 'otro' } }
        expect(PortalCommunity::SupportAnswer.chosen_model).to eq('gpt-6-luna')
      end

      it 'saves the instagram credentials from its own group' do
        sign_in(super_admin, scope: :super_admin)
        post '/super_admin/app_config?config=instagram',
             params: { app_config: { INSTAGRAM_APP_ID: 'INSTAGRAM_APP_ID', INSTAGRAM_APP_SECRET: 'IG_SECRET' } }

        expect(response).to redirect_to(super_admin_settings_path)
        expect(GlobalConfig.get('INSTAGRAM_APP_ID')['INSTAGRAM_APP_ID']).to eq('INSTAGRAM_APP_ID')
        expect(GlobalConfig.get('INSTAGRAM_APP_SECRET')['INSTAGRAM_APP_SECRET']).to eq('IG_SECRET')
      end

      it 'refuses to write facebook credentials through the instagram group' do
        sign_in(super_admin, scope: :super_admin)
        post '/super_admin/app_config?config=instagram', params: { app_config: { FB_APP_SECRET: 'HIJACKED' } }

        expect(GlobalConfig.get('FB_APP_SECRET')['FB_APP_SECRET']).not_to eq('HIJACKED')
      end
    end
  end
end
