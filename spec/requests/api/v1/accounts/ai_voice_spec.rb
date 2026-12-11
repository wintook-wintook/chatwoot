# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Cómo habla tu empresa API' do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:url) { "/api/v1/accounts/#{account.id}/ai_voice" }

  it 'el administrador lo lee y lo guarda' do
    patch url, params: { voice: { tone: 'formal', style: 'Sin emojis', signature: '— Equipo' } }, headers: admin.create_new_auth_token, as: :json
    expect(response).to have_http_status(:ok)

    get url, headers: admin.create_new_auth_token, as: :json
    expect(response.parsed_body['voice']).to include('tone' => 'formal', 'style' => 'Sin emojis', 'signature' => '— Equipo')
    expect(response.parsed_body['fields']).to include('who' => 'Quiénes somos')
  end

  it 'guarda los datos del negocio de la cuenta (para todos los agentes)' do
    business = { fixed: { what: 'Paneles solares', why: '' }, rows: [{ label: 'Horario', value: 'L-V 9 a 18' }, { label: '', value: 'x' }] }
    patch url, params: { voice: { tone: 'De usted' }, business: business }, headers: admin.create_new_auth_token, as: :json

    expect(response.parsed_body['business']).to eq('fixed' => { 'what' => 'Paneles solares', 'who' => '', 'coverage' => '', 'why' => '',
                                                                'practical' => '' },
                                                   'rows' => [{ 'label' => 'Horario', 'value' => 'L-V 9 a 18' }])
    expect(AgentBase::BusinessData.block(account.reload)).to include('- Qué vende: Paneles solares', '- Horario: L-V 9 a 18')
  end

  it 'si la cuenta nunca los guardó, salen de «Tu negocio» del agente de «Atención a prospectos»' do
    inbox = create(:inbox, account: account)
    Motor2::Functions::Form.new(account, { kind: 'prospects', name: 'Sofi', enabled: false, inbox_ids: [inbox.id],
                                           settings: { 'business_what' => 'Paneles', 'business_coverage' => 'Monterrey' } },
                                user: admin).save
    get url, headers: admin.create_new_auth_token, as: :json
    expect(response.parsed_body.dig('business', 'fixed')).to include('what' => 'Paneles', 'coverage' => 'Monterrey')
  end

  it 'guardar solo el tono no borra los datos del negocio' do
    AgentBase::BusinessData.update!(account, 'rows' => [{ 'label' => 'Horario', 'value' => '9 a 18' }])
    patch url, params: { voice: { tone: 'De tú' } }, headers: admin.create_new_auth_token, as: :json
    expect(AgentBase::BusinessData.get(account.reload)['rows']).to eq([{ 'label' => 'Horario', 'value' => '9 a 18' }])
  end

  it 'formato de los mensajes: viene con los de omisión, se guarda y «Armarlo con Dali» acomoda los combos' do
    get url, headers: admin.create_new_auth_token, as: :json
    expect(response.parsed_body['format']).to include('emojis' => 'one', 'signature' => 'first', 'spacing' => 'airy')

    patch url, params: { voice: {}, message_format: { emojis: 'none', notes: 'Con su nombre' } }, headers: admin.create_new_auth_token, as: :json
    expect(AgentBase::MessageFormat.get(account.reload)).to include('emojis' => 'none', 'notes' => 'Con su nombre')

    allow_any_instance_of(AgentBase::FormatSuggest).to receive(:chat).and_return({ 'spacing' => 'compact', 'tips' => [] }) # rubocop:disable RSpec/AnyInstance
    post "#{url}/format_suggest", params: { notes: 'todo junto', message_format: { emojis: 'none' } }, headers: admin.create_new_auth_token, as: :json
    expect(response.parsed_body['format']).to include('spacing' => 'compact', 'emojis' => 'none')
  end

  it 'un agente no lo puede cambiar' do
    patch url, params: { voice: { tone: 'x' } }, headers: agent.create_new_auth_token, as: :json
    expect(response).to have_http_status(:unauthorized).or have_http_status(:forbidden)
  end

  it 'probar arma un ejemplo sin guardar' do
    allow_any_instance_of(AgentBase::VoicePreview).to receive(:chat).and_return('Hola — Equipo') # rubocop:disable RSpec/AnyInstance
    post "#{url}/preview", params: { voice: { signature: '— Equipo' }, kind: 'prospects' }, headers: admin.create_new_auth_token, as: :json
    expect(response.parsed_body['message']).to eq('Hola — Equipo')
    expect(AgentBase::CompanyVoice.get(account.reload)['signature']).to eq('')
  end
end
