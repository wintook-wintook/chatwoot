require 'rails_helper'

RSpec.describe 'CrmZeus Integration API', type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:test_url) { 'http://crmzeus.test:3000/apiCrm/externalAccess/accessToken/api/v1/test' }
  let(:params) { { api_url_base: 'http://crmzeus.test:3000', api_access_token: 'tok' } }

  describe 'POST /api/v1/accounts/:account_id/integrations/crmzeus/test_connection' do
    it 'rechaza sin sesión' do
      post test_connection_api_v1_account_integrations_crmzeus_url(account), params: params, as: :json
      expect(response).to have_http_status(:unauthorized)
    end

    it 'rechaza a un agente' do
      post test_connection_api_v1_account_integrations_crmzeus_url(account),
           params: params, headers: agent.create_new_auth_token, as: :json
      expect(response).to have_http_status(:unauthorized)
    end

    it 'regresa el mensaje de CRMZeus cuando conecta' do
      stub_request(:post, test_url).to_return(status: 200, body: { ERROR: '0', TITULO: 'Conexión establecida' }.to_json)

      post test_connection_api_v1_account_integrations_crmzeus_url(account),
           params: params, headers: admin.create_new_auth_token, as: :json

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body['message']).to eq('Conexión establecida')
    end

    it 'regresa 422 con el error de CRMZeus' do
      stub_request(:post, test_url).to_return(status: 404, body: [{ error: true, opc: 'El token proporcionado no es válido' }].to_json)

      post test_connection_api_v1_account_integrations_crmzeus_url(account),
           params: params, headers: admin.create_new_auth_token, as: :json

      expect(response).to have_http_status(:unprocessable_entity)
      expect(response.parsed_body['error']).to eq('El token proporcionado no es válido')
    end
  end
end
