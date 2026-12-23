require 'rails_helper'

# docs/soporte_eficiente_plan.md E2: ver, buscar, retomar y quitar las pláticas propias del chat del Centro de ayuda.
RSpec.describe 'Centro de ayuda · historial del chat', type: :request do
  let(:dali) { create(:account) }
  let(:portal) do
    create(:portal, slug: Assistant::GuidePublisher.portal_slug, account: dali, config: { allowed_locales: %w[es], community: { chat: true } })
  end
  let(:acme) { create(:account, name: 'Acme') }
  let(:beta) { create(:account, name: 'Beta') }
  let(:user) { create(:user, account: acme, role: :administrator, name: 'Ana') }
  let(:url) { "/hc/#{portal.slug}/chat" }
  let(:sent) { [] }

  before do
    create(:account_user, account: beta, user: user)
    allow(Kontrolya::AiTrial).to receive(:platform_key).and_return('sk-test')
    allow_any_instance_of(PortalCommunity::DaliAnswer).to receive(:post_raw) do |_service, _key, body| # rubocop:disable RSpec/AnyInstance
      sent << body.deep_dup
      { 'choices' => [{ 'message' => { 'role' => 'assistant', 'content' => "Respuesta #{sent.size}" } }] }
    end
    sign_in!(user)
  end

  def sign_in!(someone) = cookies['cw_d_session_info'] = someone.create_new_auth_token.to_json

  def old_chat(someone: user, title: 'Mis canales', account: acme, at: 3.days.ago)
    chat = portal.portal_chats.create!(visitor_key: "u#{someone.id}", user_id: someone.id, support_account_id: account.id,
                                       title: title, last_message_at: at, created_at: at)
    chat.messages.create!(role: 'user', content: title, support_account_id: account.id, created_at: at)
    chat.messages.create!(role: 'assistant', content: 'Tienes la bandeja Ventas', support_account_id: account.id, answered: true, created_at: at)
    chat
  end

  def listed(**params)
    get "#{url}/history", params: params
    response.parsed_body['chats']
  end

  it 'lista las suyas, la más reciente primero, con su empresa; el título es la primera pregunta' do
    old = old_chat
    old_chat(someone: create(:user, account: acme), title: 'De otra persona')
    post "#{url}/messages", params: { question: "¿Cómo   facturo\n una venta?" }
    fresh = response.parsed_body['chat_id']
    expect(listed.pluck('id', 'title', 'company_name')).to eq([[fresh, '¿Cómo facturo una venta?', 'Acme'], [old.id, 'Mis canales', 'Acme']])
  end

  it 'busca en el título y en los mensajes, y pagina' do
    chat = old_chat
    old_chat(title: '100% listo')
    expect(listed(q: 'ventas').size).to eq(2)
    expect(listed(q: 'mis can').pluck('id')).to eq([chat.id])
    expect(listed(q: '%').pluck('title')).to eq(['100% listo'])
    expect(listed(q: 'nada de esto')).to eq([])

    stub_const('PortalCommunity::ChatHistory::PER_PAGE', 1)
    pages = [1, 2].map { |page| [listed(page: page).size, response.parsed_body['more']] }
    expect(pages).to eq([[1, true], [1, false]])
  end

  it 'sin elegir abre la de las últimas 24 h; una más vieja no se abre sola' do
    old_chat
    get url
    expect(response.parsed_body).to include('chat_id' => nil, 'messages' => [])
    recent = old_chat(at: 20.hours.ago)
    get url
    expect(response.parsed_body['chat_id']).to eq(recent.id)
  end

  it 'retoma una de hace días: sigue la misma, con su empresa, y vuelve a revisar' do
    chat = old_chat(account: beta)
    chat.update!(support_session: SupportSession.open!(account: beta, user: user, problem: 'revisión vieja', source: 'portal'))
    get url, params: { chat_id: chat.id }
    expect(response.parsed_body['messages'].size).to eq(2)
    expect(response.parsed_body.dig('company', 'current')).to eq(beta.id)

    post "#{url}/messages", params: { question: '¿sigue igual?', chat_id: chat.id }
    expect(response.parsed_body['chat_id']).to eq(chat.id)
    prompt = sent.last[:messages].first[:content]
    expect(prompt).to include('Retomó una plática', '«Beta»')
    expect(prompt).not_to include('revisión vieja')
    expect(chat.reload.messages.count).to eq(4)

    post "#{url}/messages", params: { question: 'ok', chat_id: chat.id }
    expect(sent.last[:messages].first[:content]).not_to include('Retomó una plática')
  end

  it 'la de otra persona no existe: ni abrir, preguntar, cambiar empresa, renombrar o quitar' do
    other = old_chat(someone: create(:user, account: acme))
    get(url, params: { chat_id: other.id })
    expect(response).to have_http_status(:not_found)
    post("#{url}/messages", params: { chat_id: other.id, question: 'hola' })
    expect(response).to have_http_status(:not_found)
    post("#{url}/company", params: { chat_id: other.id, account_id: acme.id })
    expect(response).to have_http_status(:not_found)
    patch("#{url}/history/#{other.id}", params: { title: 'x' })
    expect(response).to have_http_status(:not_found)
    delete("#{url}/history/#{other.id}")
    expect(response).to have_http_status(:not_found)
    expect(other.reload).to have_attributes(title: 'Mis canales', hidden_at: nil)
  end

  it 'le cambia el nombre y la quita de su lista sin borrarla' do
    chat = old_chat
    patch "#{url}/history/#{chat.id}", params: { title: '  Canales   de abril ' }
    expect(listed.first['title']).to eq('Canales de abril')
    patch "#{url}/history/#{chat.id}", params: { title: ' ' }
    expect(response).to have_http_status(:unprocessable_entity)

    delete "#{url}/history/#{chat.id}"
    expect(listed).to eq([])
    get url, params: { chat_id: chat.id }
    expect(response).to have_http_status(:not_found)
    expect(chat.reload.messages.count).to eq(2)
  end

  it 'si ya no es de la empresa, no ve lo que se le contestó de ella ni lo encuentra buscando' do
    chat = old_chat(account: beta)
    user.account_users.find_by(account: beta).destroy!
    get url, params: { chat_id: chat.id }
    question, answer = response.parsed_body['messages']
    expect(question['content']).to eq('Mis canales')
    expect(answer).to include('lost' => true, 'choices' => [], 'fixes' => [])
    expect(response.body).not_to include('bandeja Ventas')
    expect(listed.first['company_name']).to be_nil
    expect(listed(q: 'ventas')).to eq([])
  end

  it '«Nueva conversación» desde una vieja conserva su empresa y no deja vacías de más' do
    chat = old_chat(account: beta)
    post "#{url}/restart", params: { chat_id: chat.id }
    first = response.parsed_body
    expect(first.dig('company', 'current')).to eq(beta.id)
    post "#{url}/restart", params: { chat_id: chat.id }
    expect(response.parsed_body['chat_id']).to eq(first['chat_id'])
    expect(listed.pluck('id')).to eq([chat.id])
  end

  it 'sin sesión no hay historial' do
    cookies.delete('cw_d_session_info')
    get "#{url}/history"
    expect(response).to have_http_status(:unauthorized)
  end
end
