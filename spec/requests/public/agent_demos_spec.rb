# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Liga de prueba de un agente (página pública)' do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:inbox) { create(:channel_email, account: account).inbox }
  let(:agent) do
    Motor2::Functions::Form.new(account, { kind: 'prospects', name: 'Prospectos', enabled: true, inbox_ids: [inbox.id], settings: {} },
                                user: admin).save
  end
  let(:link) { AgentDemos::Links.create!(agent, user: admin, days: 7) }

  before do
    allow_any_instance_of(Motor2::Probe).to receive(:call).and_return({ reply: 'Claro que sí.', state: {} }) # rubocop:disable RSpec/AnyInstance
  end

  it 'abre la página, platica y cuenta las aperturas' do
    get "/prueba/#{link.token}"
    expect(response).to have_http_status(:ok)
    expect(response.body).to include('Prospectos')
    expect(link.reload.opens_count).to eq(1)

    post "/prueba/#{link.token}/platica", as: :json
    chat = response.parsed_body['chat']
    post "/prueba/#{link.token}/mensajes", params: { chat: chat, content: '¿Cuánto cuesta?' }, as: :json
    expect(response.parsed_body['messages'].pluck('content')).to eq(['¿Cuánto cuesta?', 'Claro que sí.'])

    get "/prueba/#{link.token}/mensajes", params: { chat: chat, after: response.parsed_body['messages'].last['id'] }
    expect(response.parsed_body['messages']).to eq([])
  end

  it 'la liga vencida o apagada ya no abre' do
    link.update!(active: false)

    get "/prueba/#{link.token}"
    expect(response).to have_http_status(:gone)
    post "/prueba/#{link.token}/platica", as: :json
    expect(response).to have_http_status(:unprocessable_entity)
  end

  it 'una misma conexión abre hasta 3 pláticas al día' do
    3.times { post "/prueba/#{link.token}/platica", as: :json }
    post "/prueba/#{link.token}/platica", as: :json

    expect(response).to have_http_status(:unprocessable_entity)
    expect(link.chats.count).to eq(3)
  end
end
