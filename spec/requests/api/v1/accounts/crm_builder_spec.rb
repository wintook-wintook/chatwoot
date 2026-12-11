# frozen_string_literal: true

require 'rails_helper'

# Plan-Constructor-CRM — «Construye tu Kontrolya con Dali»: platicar (OpenAI simulado), construir y deshacer.
RSpec.describe 'Constructor de CRM' do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:api) { "/api/v1/accounts/#{account.id}/crm_builder" }
  let(:openai) { 'https://api.openai.com/v1/chat/completions' }

  def reply_with(*messages)
    stub_request(:post, openai).to_return(*messages.map { |m| { status: 200, body: { choices: [{ message: m }] }.to_json } })
  end

  def tool_call(name, args)
    { role: 'assistant', content: nil, tool_calls: [{ id: 'c1', type: 'function', function: { name: name, arguments: args.to_json } }] }
  end

  before { create(:integrations_hook, account: account, app_id: 'openai', status: 'enabled', settings: { 'api_key' => 'sk-test' }) }

  it 'solo el Administrador' do
    get api, headers: agent.create_new_auth_token
    expect(response).to have_http_status(:unauthorized).or have_http_status(:forbidden)
  end

  it 'Dali arma el plano platicando; «Construir» lo aplica y «Deshacer» lo regresa' do
    plan = { cambios: { case_types: [{ name: 'Venta de equipo', case_class: 'commercial', stages: %w[Nuevo Cotizado Negociación] }],
                        modules: { workshop: true }, equipment_types: ['computer'] } }
    reply_with(tool_call('actualizar_plano', plan), { role: 'assistant', content: 'Así te propongo que quede…' })
    post "#{api}/messages", params: { content: 'Somos una empresa de TI' }, headers: admin.create_new_auth_token, as: :json
    body = response.parsed_body
    expect(body['messages'].last['content']).to eq('Así te propongo que quede…')
    expect(body['changes'].pluck('label').join).to include('Venta de equipo', 'Computadoras')

    post "#{api}/build", headers: admin.create_new_auth_token, as: :json
    expect(response.parsed_body.dig('built', 'done')).to be_present
    expect(account.case_types.exists?(name: 'Venta de equipo')).to be(true)
    expect(response.parsed_body['changes']).to be_empty

    post "#{api}/build", headers: admin.create_new_auth_token, as: :json
    expect(response).to have_http_status(:unprocessable_entity)

    post "#{api}/undo", headers: admin.create_new_auth_token, as: :json
    expect(account.case_types.exists?(name: 'Venta de equipo')).to be(false)
  end

  it 'si dice que lo anotó sin anotarlo, el código lo anota' do
    reply_with({ role: 'assistant', content: 'Todavía no tenemos facturación, pero ya lo anoté.' })
    post "#{api}/messages", params: { content: '¿Me haces las facturas?' }, headers: admin.create_new_auth_token, as: :json
    expect(response.parsed_body.dig('plan', 'requests')).to eq(['¿Me haces las facturas?'])
  end

  it 'Dali no apaga un módulo que la cuenta ya tiene prendido' do
    reply_with(tool_call('actualizar_plano', { cambios: { modules: { route_sales: false } } }), { role: 'assistant', content: 'Listo' })
    post "#{api}/messages", params: { content: 'Hola' }, headers: admin.create_new_auth_token, as: :json
    expect(response.parsed_body['changes']).to be_empty
  end
end
