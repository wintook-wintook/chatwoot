require 'rails_helper'

# docs/agente_soporte_plan.md §10.2 F23 (D17a–D17b): «Arreglar» y «Deshacer» en el chat del Centro de ayuda de Dali.
RSpec.describe 'Centro de ayuda · Arreglar desde el chat (F23)', type: :request do
  let(:dali) { create(:account) }
  let(:portal) do
    create(:portal, slug: Assistant::GuidePublisher.portal_slug, account: dali, config: { allowed_locales: %w[es], community: { chat: true } })
  end
  let(:company) { create(:account, name: 'Acme') }
  let(:user) { create(:user, account: company, role: :agent, name: 'Pedro Ramírez') }
  let(:setting) { user.notification_settings.find_by(account_id: company.id) }
  let(:url) { "/hc/#{portal.slug}/chat" }

  before do
    allow(Support::Checks::System).to receive(:mail_down?).and_return(false)
    setting.update!(selected_email_flags: [], selected_push_flags: [])
    call = { 'role' => 'assistant', 'content' => nil,
             'tool_calls' => [{ 'id' => 'c1', 'type' => 'function',
                                'function' => { 'name' => 'support_check', 'arguments' => { checks: ['access'] }.to_json } }] }
    replies = [call, { 'role' => 'assistant', 'content' => 'Si quieres, lo arreglo: dale Confirmar.' }]
    allow_any_instance_of(PortalCommunity::DaliAnswer).to receive(:complete) { replies.shift } # rubocop:disable RSpec/AnyInstance
  end

  def sign_in_panel!(someone = user) = cookies['cw_d_session_info'] = someone.create_new_auth_token.to_json

  def ask!
    sign_in_panel!
    post "#{url}/messages", params: { question: 'no me llegan los avisos', tz: 'America/Mexico_City' }
    response.parsed_body['message']
  end

  def fix_url(message, fix, action) = "#{url}/messages/#{message['id']}/fixes/#{fix['id']}/#{action}"

  it 'la respuesta trae la tarjeta sin la ficha; al confirmar se arregla (bitácora «portal») y no sirve dos veces' do
    message = ask!
    fix = message['fixes'].first
    expect(fix).to include('type' => 'support_fix', 'status' => 'pending')
    expect(fix.keys).not_to include('payload', 'account_id')

    post fix_url(message, fix, 'confirm'), params: { choice: 'lo que sea' }
    expect(response.parsed_body['fix']).to include('status' => 'done')
    expect(response.parsed_body.dig('fix', 'result', 'label')).to eq('Listo: ya quedó arreglado.')
    expect(setting.reload.email_conversation_assignment).to be(true)
    expect(SupportFixLog.last).to have_attributes(source: 'portal', account_id: company.id, user_id: user.id)

    post fix_url(message, fix, 'confirm')
    expect(response).to have_http_status(:not_found)
  end

  it 'se deshace desde el chat y la plática lo recuerda' do
    message = ask!
    fix = message['fixes'].first
    post fix_url(message, fix, 'confirm')

    post fix_url(message, fix, 'undo')
    expect(response.parsed_body.dig('fix', 'result')).to include('undone' => true)
    expect(setting.reload.selected_email_flags).to eq([])

    get url
    expect(response.parsed_body['messages'].last['fixes'].first.dig('result', 'undone')).to be(true)
  end

  it 'nadie más la puede usar: sin sesión, otra persona, ni quien ya no está en la empresa' do
    message = ask!
    fix = message['fixes'].first

    other = create(:user, account: company, role: :administrator)
    sign_in_panel!(other)
    post fix_url(message, fix, 'confirm')
    expect(response).to have_http_status(:unauthorized).or have_http_status(:not_found)

    sign_in_panel!
    company.account_users.find_by(user: user).destroy!
    post fix_url(message, fix, 'confirm')
    expect(response.parsed_body['error']).to eq('Ya no tienes acceso a esa empresa.')
    expect(SupportFixLog.count).to eq(0)
  end
end
