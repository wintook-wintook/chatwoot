require 'rails_helper'

# docs/soporte_eficiente_plan.md, «Test del canal»: la tarjeta en el chat del Centro de ayuda de Dali.
RSpec.describe 'Centro de ayuda · Test del canal', type: :request do
  let(:portal) do
    create(:portal, slug: Assistant::GuidePublisher.portal_slug, account: create(:account),
                    config: { allowed_locales: %w[es], default_locale: 'es', community: { chat: true } })
  end
  let(:company) { create(:account, name: 'Acme') }
  let(:user) { create(:user, account: company, role: :administrator) }
  let(:url) { "/hc/#{portal.slug}/chat" }
  let!(:inbox) { create(:inbox, account: company, name: 'Sitio web') }

  before do
    call = { 'role' => 'assistant', 'content' => nil,
             'tool_calls' => [{ 'id' => 'c1', 'type' => 'function',
                                'function' => { 'name' => 'probar_canal', 'arguments' => '{"canal":"Sitio web"}' } }] }
    replies = [call, { 'role' => 'assistant', 'content' => 'No puedo.' }]
    allow_any_instance_of(PortalCommunity::DaliAnswer).to receive(:complete) { replies.shift } # rubocop:disable RSpec/AnyInstance
  end

  def sign_in_panel!(someone = user) = cookies['cw_d_session_info'] = someone.create_new_auth_token.to_json

  def ask!(someone = user)
    sign_in_panel!(someone)
    post "#{url}/messages", params: { question: '¿puedes probar mi canal?' }
    response.parsed_body['message']
  end

  def go(message, action) = post("#{url}/messages/#{message['id']}/channel_test/#{action}")

  it 'ofrece la tarjeta, espera el mensaje, contesta y al terminar Dali lo dice una sola vez' do
    message = ask!
    expect(message['channel_test']).to include('status' => 'ready', 'mode' => 'receive_first', 'inbox_name' => 'Sitio web')
    expect(ChannelTest.last).to have_attributes(account_id: company.id, inbox_id: inbox.id, user_id: user.id)

    go(message, 'start')
    expect(response.parsed_body['test']).to include('status' => 'running', 'deadline' => be_present)
    conversation = create(:conversation, account: company, inbox: inbox)
    create(:message, account: company, inbox: inbox, conversation: conversation, message_type: :incoming, content: message['channel_test']['code'])

    go(message, 'check')
    expect(response.parsed_body['test']).to include('status' => 'done', 'receive_status' => 'received', 'send_status' => 'accepted')
    expect(response.parsed_body['message']).to include('content' => include('Terminé la prueba de «Sitio web»', '¿Te llegó mi respuesta'),
                                                       'choices' => ['Sí, me llegó', 'No salen mis mensajes de «Sitio web»'])
    go(message, 'check')
    expect(response.parsed_body['message']).to be_nil

    get url
    expect(response.parsed_body['messages'].map { |row| row.dig('channel_test', 'status') }).to eq([nil, 'done', nil])
  end

  it 'se cancela, y nadie más la usa: sin sesión, otra persona o quien ya no es Administrador' do
    message = ask!
    sign_in_panel!(create(:user, account: company, role: :administrator))
    go(message, 'start')
    expect(response).to have_http_status(:not_found)

    sign_in_panel!
    company.account_users.find_by(user: user).update!(role: :agent)
    go(message, 'start')
    expect(response).to have_http_status(:forbidden)

    company.account_users.find_by(user: user).update!(role: :administrator)
    go(message, 'cancel')
    expect(response.parsed_body['test']).to include('status' => 'cancelled')
    go(message, 'start')
    expect(response).to have_http_status(:unprocessable_entity)

    cookies.delete('cw_d_session_info')
    go(message, 'start')
    expect(response).to have_http_status(:unauthorized)
  end

  it 'a quien no es Administrador no se la ofrece' do
    expect(ask!(create(:user, account: company, role: :agent))).to include('content' => 'No puedo.', 'channel_test' => nil)
    expect(ChannelTest.count).to eq(0)
  end
end
