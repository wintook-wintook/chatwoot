require 'rails_helper'

RSpec.describe 'Centro de ayuda · Comunidad (chat del portal)', type: :request do
  let(:account) { create(:account) }
  let(:agent) { create(:user, account: account) }
  let(:chat_on) { true }
  let(:portal) do
    create(:portal, slug: Assistant::GuidePublisher.portal_slug, account: account,
                    config: { allowed_locales: %w[es], community: { chat: chat_on } })
  end
  let(:article) { create(:article, portal: portal, account: account, author: agent, title: 'Facturas', slug: 'facturas') }
  let(:user) { create(:user, account: create(:account), name: 'Pedro Ramírez') }
  let(:url) { "/hc/#{portal.slug}/chat" }
  let(:redis_keys) { [] }
  let(:answer) do
    PortalCommunity::ChatAnswer::Result.new(content: 'Ve a Ventas › Facturas.', article_ids: [article.id], answered: true)
  end

  before do
    allow(Redis::Alfred).to receive(:incr).and_wrap_original do |original, key|
      redis_keys << key
      original.call(key)
    end
    allow_any_instance_of(PortalCommunity::ChatAnswer).to receive(:answer).and_return(answer) # rubocop:disable RSpec/AnyInstance
    # docs/preguntas_de_mi_cuenta_plan.md F1b: en el portal de Dali con sesión contesta DaliAnswer (probado en su spec).
    # Aquí se prueba lo del chat (límites, 👎, huecos, casos) con el modelo de artículos detrás, como si usara solo guías.
    allow_any_instance_of(PortalCommunity::DaliAnswer).to receive(:answer) do |dali, question, history: []| # rubocop:disable RSpec/AnyInstance
      guides = PortalCommunity::ChatAnswer.new(portal: portal).answer(question, history: history, article: dali.article)
      PortalCommunity::DaliAnswer::Result.new(content: guides.content, article_ids: guides.article_ids, answered: guides.answered,
                                              failed: guides.failed, support: false, choices: [])
    end
  end

  after { redis_keys.uniq.each { |key| Redis::Alfred.delete(key) } }

  def sign_in_panel!(someone = user)
    cookies['cw_d_session_info'] = someone.create_new_auth_token.to_json
  end

  it 'no existe si el portal no prendió el chat' do
    portal.update!(config: { allowed_locales: %w[es] })
    get url
    expect(response).to have_http_status(:not_found)
  end

  it 'sin sesión pide iniciar sesión y no deja preguntar' do
    get url
    expect(response.parsed_body).to include('viewer' => { 'identified' => false, 'needs' => 'login' }, 'messages' => [])
    post "#{url}/messages", params: { question: '¿Cómo facturo?' }
    expect(response).to have_http_status(:unauthorized)
  end

  it 'con sesión pregunta, guarda la plática y regresa la respuesta con sus fuentes' do
    sign_in_panel!
    post "#{url}/messages", params: { question: '¿Cómo facturo?' }
    expect(response).to have_http_status(:ok)
    message = response.parsed_body['message']
    expect(message).to include('role' => 'assistant', 'content' => 'Ve a Ventas › Facturas.', 'answered' => true)
    expect(message['sources']).to eq([{ 'title' => 'Facturas', 'url' => "/hc/#{portal.slug}/articles/facturas" }])

    chat = PortalChat.last
    expect(chat).to have_attributes(user_id: user.id, questions_count: 1, author_name: 'Pedro Ramírez')
    expect(chat.messages.pluck(:role)).to eq(%w[user assistant])

    get url
    expect(response.parsed_body['messages'].size).to eq(2)
  end

  it 'califica la respuesta; el motivo solo se guarda con 👎; otro visitante no puede calificarla' do
    sign_in_panel!
    post "#{url}/messages", params: { question: '¿Cómo facturo?' }
    id = response.parsed_body['message']['id']

    post "#{url}/messages/#{id}/rating", params: { value: 'up', reason: 'ignorado' }
    expect(PortalChatMessage.find(id)).to have_attributes(rating: 'up', reason: nil)
    post "#{url}/messages/#{id}/rating", params: { value: 'down', reason: 'No dice dónde está el sello' }
    expect(PortalChatMessage.find(id)).to have_attributes(rating: 'down', reason: 'No dice dónde está el sello')
    expect(response.parsed_body['retry']).to be(true) # 1 intento por defecto: todavía no cuenta en Super Admin
    expect(AssistantGuideGap.count).to eq(0)
    post "#{url}/messages/#{id}/rating", params: { value: 'meh' }
    expect(response).to have_http_status(:unprocessable_entity)

    sign_in_panel!(create(:user, account: account))
    post "#{url}/messages/#{id}/rating", params: { value: 'up' }
    expect(response).to have_http_status(:not_found)
  end

  it 'las respuestas fijas salen en el idioma principal del portal' do
    allow_any_instance_of(PortalCommunity::ChatAnswer).to receive(:answer).and_call_original # rubocop:disable RSpec/AnyInstance
    portal.update!(config: { allowed_locales: %w[es], default_locale: 'es', community: { chat: true } })
    sign_in_panel!
    post "#{url}/messages", params: { question: '¿Cómo cambio el idioma del teclado?' }
    expect(response.parsed_body['message']['content']).to eq(I18n.t('portal_community.chat.not_found', locale: :es))
  end

  it 'en el portal de Dali lo que no supo va a Super Admin, pero una falla de OpenAI no' do
    sign_in_panel!
    allow_any_instance_of(PortalCommunity::ChatAnswer).to receive(:answer).and_return( # rubocop:disable RSpec/AnyInstance
      PortalCommunity::ChatAnswer::Result.new(content: 'No pude', article_ids: [], answered: false, failed: true)
    )
    post "#{url}/messages", params: { question: '¿Cómo configuro WhatsApp?' }
    expect(AssistantGuideGap.count).to eq(0)

    allow_any_instance_of(PortalCommunity::ChatAnswer).to receive(:answer).and_return( # rubocop:disable RSpec/AnyInstance
      PortalCommunity::ChatAnswer::Result.new(content: 'No lo encontré', article_ids: [], answered: false)
    )
    post "#{url}/messages", params: { question: '¿Cómo configuro WhatsApp?' }
    expect(AssistantGuideGap.last).to have_attributes(reason: 'no_guide', question: '¿Cómo configuro WhatsApp?')
  end

  it 'le pasa a la respuesta el artículo abierto (solo si es de este portal y está publicado)' do
    sign_in_panel!
    expect_any_instance_of(PortalCommunity::ChatAnswer).to receive(:answer) # rubocop:disable RSpec/AnyInstance
      .with('¿Y esto?', history: [], article: article).and_return(answer)
    post "#{url}/messages", params: { question: '¿Y esto?', article_slug: article.slug }
    expect(response).to have_http_status(:ok)
  end

  it 'limita las preguntas por visitante al día con el tope del portal' do
    portal.update!(config: { allowed_locales: %w[es], community: { chat: true, limits: { questions_per_visitor: 1 } } })
    sign_in_panel!
    post "#{url}/messages", params: { question: 'Primera' }
    post "#{url}/messages", params: { question: 'Segunda' }
    expect(response).to have_http_status(:too_many_requests)
  end

  it 'limita las preguntas de todo el portal al día y el largo de la pregunta con lo que diga el portal' do
    portal.update!(config: { allowed_locales: %w[es],
                             community: { chat: true, limits: { questions_per_portal: 1, max_question: 100 } } })
    sign_in_panel!
    get url
    expect(response.parsed_body['max_question']).to eq(100)
    post "#{url}/messages", params: { question: 'x' * 101 }
    expect(response).to have_http_status(:unprocessable_entity)
    post "#{url}/messages", params: { question: 'Primera' }
    sign_in_panel!(create(:user, account: create(:account)))
    post "#{url}/messages", params: { question: 'De otra persona' }
    expect(response).to have_http_status(:too_many_requests)
  end

  it 'el chat aparece en las páginas del portal solo si está prendido' do
    allow(Webpacker.manifest).to receive(:lookup!).and_return('/packs/fake.js')
    portal.update!(custom_domain: 'www.example.com')
    get "/hc/#{portal.slug}/articles/#{article.slug}"
    expect(response.body).to include('id="cw-hc-chat"', 'data-hc-mode="chat"', "data-article-slug=\"#{article.slug}\"")

    portal.update!(config: { allowed_locales: %w[es] })
    get "/hc/#{portal.slug}/articles/#{article.slug}"
    expect(response.body).not_to include('cw-hc-chat')
    expect(response.body).not_to include('data-hc-mode')
  end

  describe 'con 👎 vuelve a buscar (community.chat_retries)' do
    let(:portal) do
      create(:portal, slug: Assistant::GuidePublisher.portal_slug, account: account,
                      config: { allowed_locales: %w[es], community: { chat: true, chat_retries: 1 } })
    end

    def ask_and_rate_down
      sign_in_panel!
      post "#{url}/messages", params: { question: '¿Cómo facturo?' }
      id = response.parsed_body.dig('message', 'id')
      post "#{url}/messages/#{id}/rating", params: { value: 'down' }
      id
    end

    it 'el 👎 pide otro intento, el intento no repite artículos y al acabarse los intentos ya no pide más' do
      id = ask_and_rate_down
      expect(response.parsed_body).to include('rating' => 'down', 'retry' => true)
      expect(AssistantGuideGap.count).to eq(0)

      other = PortalCommunity::ChatAnswer::Result.new(content: 'Revisa tu sello.', article_ids: [], answered: true)
      expect_any_instance_of(PortalCommunity::ChatAnswer).to receive(:answer) # rubocop:disable RSpec/AnyInstance
        .with('¿Cómo facturo?', hash_including(rejected: [PortalChatMessage.find(id)])).and_return(other)
      post "#{url}/messages/#{id}/retry"
      retry_message = response.parsed_body['message']
      expect(retry_message).to include('attempt' => 1, 'retry_of_id' => id, 'content' => 'Revisa tu sello.')

      post "#{url}/messages/#{id}/retry"
      expect(response).to have_http_status(:unprocessable_entity)

      post "#{url}/messages/#{retry_message['id']}/rating", params: { value: 'down' }
      expect(response.parsed_body['retry']).to be(false)
      expect(AssistantGuideGap.sole).to have_attributes(question: '¿Cómo facturo?', occurrences: 1)
    end

    it 'la segunda respuesta también avisa si su rol no entra a lo que explica la guía' do
      article.update!(meta: { 'areas' => ['settings'] })
      id = ask_and_rate_down
      post "#{url}/messages/#{id}/retry"
      expect(response.parsed_body.dig('message', 'content')).to start_with('Ve a Ventas › Facturas.').and match(/Ojo:|Note:/)

      user.account_users.first.administrator!
      other = PortalChatMessage.find(id).portal_chat.messages.create!(role: 'assistant', content: 'x', answered: true, rating: 'down')
      post "#{url}/messages/#{other.id}/retry"
      expect(response.parsed_body.dig('message', 'content')).to eq('Ve a Ventas › Facturas.')
    end

    it 'si no hay otra respuesta, ese 👎 cuenta en Super Admin' do
      id = ask_and_rate_down
      none = PortalCommunity::ChatAnswer::Result.new(content: 'No encontré otra.', article_ids: [], answered: false)
      allow_any_instance_of(PortalCommunity::ChatAnswer).to receive(:answer).and_return(none) # rubocop:disable RSpec/AnyInstance
      post "#{url}/messages/#{id}/retry"
      expect(response.parsed_body['message']).to include('answered' => false, 'retry_of_id' => id)
      expect(AssistantGuideGap.sole.occurrences).to eq(1)
      expect(PortalChatMessage.find(id).gap_counted).to be(true)
    end

    it 'con 0 intentos pide «¿Qué faltó?» de inmediato' do
      portal.update!(config: { allowed_locales: %w[es], community: { chat: true, chat_retries: 0 } })
      ask_and_rate_down
      expect(response.parsed_body['retry']).to be(false)
      expect(AssistantGuideGap.sole.occurrences).to eq(1)
    end
  end

  it '«Nueva conversación» deja la plática anterior guardada y lo siguiente va en una nueva' do
    sign_in_panel!
    post "#{url}/restart"
    expect(PortalChat.count).to eq(0)
    post "#{url}/messages", params: { question: '¿Cómo facturo?' }
    post "#{url}/restart"
    post "#{url}/restart"
    expect(PortalChat.count).to eq(2)
    get url
    expect(response.parsed_body['messages']).to eq([])
    post "#{url}/messages", params: { question: '¿Y las notas de crédito?' }
    expect(PortalChat.last.messages.pluck(:role)).to eq(%w[user assistant])
    expect(PortalChat.first.messages.count).to eq(2)
  end

  # Agente de soporte · F9 (docs/agente_soporte_plan.md): «algo no me funciona» lo revisa con la cuenta de su empresa.
  describe 'soporte en el portal de Dali' do
    let(:beta) { create(:account, name: 'Beta') }

    let(:replies) { [] }

    def tool_reply(name, args = {})
      { 'role' => 'assistant', 'content' => nil,
        'tool_calls' => [{ 'id' => 'c1', 'type' => 'function', 'function' => { 'name' => name, 'arguments' => args.to_json } }] }
    end

    before do
      create(:account_user, account: beta, user: user)
      allow_any_instance_of(PortalCommunity::DaliAnswer).to receive(:answer).and_call_original # rubocop:disable RSpec/AnyInstance
      allow_any_instance_of(PortalCommunity::DaliAnswer).to receive(:complete) { replies.shift } # rubocop:disable RSpec/AnyInstance
      allow(Support::Checks::System).to receive(:mail_down?).and_return(false)
    end

    it 'pregunta la empresa con botones, revisa al elegir y su 👎 no busca otra respuesta en los artículos' do
      replies.push(tool_reply('necesito_empresa'), { 'role' => 'assistant', 'content' => 'Tu bandeja pide reconectar.' })
      sign_in_panel!
      post "#{url}/messages", params: { question: 'no me llegan los correos', tz: 'America/Mexico_City' }
      ask = response.parsed_body['message']
      expect(ask).to include('support' => true, 'choices' => [user.accounts.where.not(id: beta.id).first.name, 'Beta'].sort)

      post "#{url}/messages", params: { question: 'Beta' }
      reply = response.parsed_body['message']
      expect(reply).to include('content' => 'Tu bandeja pide reconectar.', 'support' => true, 'answered' => true)
      expect(PortalChat.last).to have_attributes(support_account_id: beta.id)

      post "#{url}/messages/#{reply['id']}/rating", params: { value: 'down' }
      expect(response.parsed_body).to include('rating' => 'down', 'retry' => false)
    end

    it 'una pregunta de uso: el modelo busca en las guías, la cita y su 👎 sí busca otra (D6)' do
      link = "/hc/#{portal.slug}/articles/#{article.slug}"
      allow(PortalCommunity::ArticleSearch).to receive(:new).and_return(
        instance_double(PortalCommunity::ArticleSearch, search: [PortalCommunity::ArticleSearch::Hit.new(article: article, solutions: [])])
      )
      replies.push(tool_reply('buscar_guias', { texto: 'facturar' }), { 'role' => 'assistant', 'content' => "Ve a Ventas › Facturas. #{link}" })
      sign_in_panel!
      post "#{url}/messages", params: { question: '¿Cómo facturo?' }
      expect(response.parsed_body['message']).to include('support' => false, 'answered' => true)
      expect(PortalChatMessage.last).to have_attributes(article_ids: [article.id], support: false)
    end

    it 'si no supo (no_lo_se), cuenta como hueco de las guías' do
      replies.push(tool_reply('no_lo_se'), { 'role' => 'assistant', 'content' => 'No lo sé.' })
      sign_in_panel!
      post "#{url}/messages", params: { question: '¿Cómo timbro con el SAT?' }
      expect(response.parsed_body['message']).to include('answered' => false, 'support' => false)
      expect(AssistantGuideGap.last).to have_attributes(question: '¿Cómo timbro con el SAT?')
    end
  end
end
