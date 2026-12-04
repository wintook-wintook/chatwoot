# frozen_string_literal: true

require 'rails_helper'

# Ajustes › Reglas de uso › Reglas a auditar: el administrador las cambia; los demás solo las leen.
RSpec.describe 'Case settings: reglas de uso' do
  let(:account) { create(:account) }
  let(:admin)   { create(:user, account: account, role: :administrator) }
  let(:agent)   { create(:user, account: account, role: :agent) }
  let(:api)     { "/api/v1/accounts/#{account.id}/case_setting" }

  it 'trae las vigentes y el catálogo' do
    get api, headers: admin.create_new_auth_token
    body = response.parsed_body
    expect(body['usage_rules']['next_step']).to eq('on' => true, 'value' => nil)
    expect(body['usage_rules_catalog'].pluck('key')).to include('unreported_meetings')
  end

  it 'el administrador prende una y cambia su tolerancia' do
    patch api, params: { case_setting: { usage_rules: { stale_opportunities: { on: true, value: 20 } } } },
               headers: admin.create_new_auth_token, as: :json
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body['usage_rules']['stale_opportunities']).to eq('on' => true, 'value' => 20)
    expect(CaseSetting.for_account(account).usage_rule_on?(:stale_opportunities)).to be(true)
  end

  it 'un agente no puede cambiarlas' do
    patch api, params: { case_setting: { usage_rules: { next_step: { on: false } } } },
               headers: agent.create_new_auth_token, as: :json
    expect(response).to have_http_status(:forbidden)
  end
end
