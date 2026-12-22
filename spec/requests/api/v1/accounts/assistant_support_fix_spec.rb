# frozen_string_literal: true

require 'rails_helper'

# docs/agente_soporte_plan.md §10.2 F19: la tarjeta «Arreglar» de Dali por la misma ruta de «Confirmar» que las
# demás propuestas. OpenAI no se llama: se simulan sus respuestas (Assistant::Chat#complete).
RSpec.describe 'Assistant API · Arreglar (F19)' do
  let(:account) { create(:account) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:base) { "/api/v1/accounts/#{account.id}/assistant" }
  let(:setting) { agent.notification_settings.find_by(account_id: account.id) }

  before do
    allow(Support::Checks::System).to receive(:mail_down?).and_return(false)
    setting.update!(selected_email_flags: [], selected_push_flags: [])
    call = { 'role' => 'assistant', 'content' => nil,
             'tool_calls' => [{ 'id' => 'c1', 'type' => 'function',
                                'function' => { 'name' => 'support_check',
                                                'arguments' => { checks: ['access'], problem: 'no me llegan los avisos' }.to_json } }] }
    allow_any_instance_of(Assistant::Chat).to receive(:complete) # rubocop:disable RSpec/AnyInstance
      .and_return(call, { 'role' => 'assistant', 'content' => 'Si quieres, lo arreglo: dale Confirmar.' })
    post "#{base}/messages", params: { content: 'no me llegan los avisos', tz: 'America/Mexico_City' },
                             headers: agent.create_new_auth_token, as: :json
  end

  def card = response.parsed_body.dig('message', 'proposals').find { |proposal| proposal['type'] == 'support_fix' }

  def confirm(proposal, payload = {})
    post "#{base}/proposals/#{proposal['id']}/confirm", params: { payload: payload, tz: 'America/Mexico_City' },
                                                        headers: agent.create_new_auth_token, as: :json
  end

  it 'sale la tarjeta y al confirmar se arregla; lo que mande el navegador además de la ficha no cuenta' do
    proposal = card
    expect(proposal['labels']['rows'].map(&:first)).to eq(%w[WHAT CHANGE UNDO])

    confirm(proposal, { key: 'otro_arreglo', params: { user_id: 1 } })
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.dig('proposal', 'status')).to eq('done')
    expect(response.parsed_body.dig('proposal', 'result', 'label')).to eq('Listo: ya quedó arreglado.')
    expect(setting.reload.email_conversation_assignment).to be(true)
    expect(SupportFixLog.last).to have_attributes(fix_key: 'own_email_notices', user_id: agent.id)
  end

  it 'una ficha cambiada desde el navegador no sirve' do
    confirm(card, { ticket: 'inventada' })
    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.parsed_body['error']).to include('ya venció o ya se usó')
    expect(SupportFixLog.count).to eq(0)
  end
end
