require 'rails_helper'

RSpec.describe PortalCommunity::ChatAnswer do
  let(:account) { create(:account) }
  let(:openai) { 'https://api.openai.com/v1/chat/completions' }
  let(:agent) { create(:user, account: account) }
  let!(:hook) { create(:integrations_hook, account: account, app_id: 'openai', settings: { 'api_key' => 'sk-cuenta' }) }
  let(:portal) do
    create(:portal, slug: 'cliente-chat', account: account, name: 'Ayuda Demo',
                    config: { allowed_locales: %w[es], community: { comments: true, chat: true } })
  end
  let!(:billing) do
    create(:article, portal: portal, account: account, author: agent, title: 'Facturación electrónica',
                     content: 'Para timbrar una factura ve a Ventas › Facturas y pulsa Timbrar. Necesitas tu sello digital.',
                     meta: { 'tags' => %w[factura timbrar cfdi] })
  end

  before { create(:article, portal: portal, account: account, author: agent, title: 'Agenda', content: 'Cómo agendar visitas.') }

  def reply_with(json)
    stub_request(:post, openai).to_return(status: 200, headers: { 'Content-Type' => 'application/json' },
                                          body: { choices: [{ message: { content: json.to_json } }] }.to_json)
  end

  it 'si ningún artículo coincide no llama a OpenAI y dice que no lo encontró' do
    result = described_class.new(portal: portal).answer('¿cómo cambio el idioma del teclado?')
    expect(result.answered).to be(false)
    expect(result.content).to eq(I18n.t('portal_community.chat.not_found'))
    expect(a_request(:post, openai)).not_to have_been_made
  end

  it 'contesta con la llave de la cuenta, solo con los artículos que encontró, y se queda solo con los citados reales' do
    reply_with(answer: '1. Ve a Ventas › Facturas. 2. Pulsa Timbrar.', article_ids: [billing.id, 999_999], answered: true)
    result = described_class.new(portal: portal).answer('¿Cómo timbro una factura?')

    expect(result).to have_attributes(answered: true, article_ids: [billing.id])
    expect(result.content).to include('Timbrar')
    expect(result.content).to end_with("[Facturación electrónica](/hc/cliente-chat/articles/#{billing.slug})")
    expect(a_request(:post, openai).with(headers: { 'Authorization' => 'Bearer sk-cuenta' }) do |req|
      body = JSON.parse(req.body)
      prompt = body['messages'].last['content']
      body['model'] == AiModels::AGENTS && prompt.include?('Facturación electrónica') && prompt.exclude?('Cómo agendar visitas')
    end).to have_been_made
  end

  it 'a un saludo contesta el saludo, sin artículo y sin llamar a OpenAI; con pregunta sí busca' do
    hello = I18n.t('portal_community.chat.greeting', agent: 'Dali Soporte')
    ['Hola', '¡Hola, buenas tardes!', 'Buen día'].each do |text|
      expect(described_class.new(portal: portal).answer(text)).to have_attributes(content: hello,
                                                                                  article_ids: [])
    end
    expect(a_request(:post, openai)).not_to have_been_made
    reply_with(answer: 'ok', article_ids: [billing.id], answered: true)
    expect(described_class.new(portal: portal).answer('Hola, ¿cómo timbro una factura?').article_ids).to eq([billing.id])
  end

  it 'no enseña el número interno de un artículo: dice su título' do
    reply_with(answer: "El artículo #{billing.id} lo explica; el artículo 29 de la ley, no.", article_ids: [billing.id], answered: true)
    expect(described_class.new(portal: portal).answer('¿Cómo timbro una factura?').content)
      .to start_with('El artículo «Facturación electrónica» lo explica; el artículo 29 de la ley, no.')
  end

  it 'pide formato Markdown y marca el artículo abierto' do
    reply_with(answer: 'ok', article_ids: [billing.id], answered: true)
    described_class.new(portal: portal).answer('¿y esto dónde lo veo?', article: billing)

    expect(a_request(:post, openai).with do |req|
      messages = JSON.parse(req.body)['messages']
      messages.first['content'].include?('lista numerada') &&
        messages.last['content'].include?("[#{billing.id}] Facturación electrónica (ARTÍCULO ABIERTO")
    end).to have_been_made
  end

  it 'manda las soluciones aprobadas del artículo como no oficiales' do
    billing.portal_comments.create!(portal: portal, body: 'Si falla el timbrado revisa la vigencia del sello', author_name: 'Ana López',
                                    author_email: 'a@example.com', status: 'approved', solution: true)
    reply_with(answer: 'ok', article_ids: [billing.id], answered: true)
    described_class.new(portal: portal).answer('falla el timbrado de la factura')

    expect(a_request(:post, openai).with { |req| JSON.parse(req.body)['messages'].last['content'].include?('Ana L.: Si falla') })
      .to have_been_made
  end

  it 'sin integración de OpenAI no contesta (portal de cliente)' do
    hook.destroy!
    result = described_class.new(portal: portal).answer('¿Cómo timbro una factura?')
    expect(result.answered).to be(false)
    expect(result.content).to eq(I18n.t('portal_community.chat.unavailable'))
    expect(result.failed).to be(true)
  end

  describe 'portal de Dali' do
    let(:portal) do
      create(:portal, slug: Assistant::GuidePublisher.portal_slug, account: account,
                      config: { allowed_locales: %w[es], community: { comments: true, chat: true } })
    end

    it 'usa la llave de Kontrolya, no la de la cuenta' do
      allow(Kontrolya::AiTrial).to receive(:platform_key).and_return('sk-kontrolya')
      reply_with(answer: 'ok', article_ids: [billing.id], answered: true)
      described_class.new(portal: portal).answer('¿Cómo timbro una factura?')
      expect(a_request(:post, openai).with(headers: { 'Authorization' => 'Bearer sk-kontrolya' })).to have_been_made
    end

    it 'si el servidor no tiene la llave de Kontrolya usa la de la cuenta dueña del portal' do
      allow(Kontrolya::AiTrial).to receive(:platform_key).and_return(nil)
      reply_with(answer: 'ok', article_ids: [billing.id], answered: true)
      described_class.new(portal: portal).answer('¿Cómo timbro una factura?')
      expect(a_request(:post, openai).with(headers: { 'Authorization' => 'Bearer sk-cuenta' })).to have_been_made
    end
  end

  describe 'otro intento después de un 👎' do
    let(:chat) { PortalChat.create!(portal: portal, visitor_key: 'v') }
    let(:rejected) do
      chat.messages.create!(role: 'assistant', content: 'Ve a Ventas › Facturas.', answered: true, rating: 'down',
                            article_ids: [billing.id])
    end

    it 'no vuelve a usar los artículos de la respuesta con 👎 y, si no queda otro, dice que no hay otra respuesta' do
      result = described_class.new(portal: portal).answer('¿Cómo timbro una factura?', rejected: [rejected])
      expect(result).to have_attributes(answered: false, content: I18n.t('portal_community.chat.no_other'))
      expect(a_request(:post, openai)).not_to have_been_made
    end

    it 'con otro artículo, le pasa al modelo la respuesta que no sirvió para que no la repita' do
      other = create(:article, portal: portal, account: account, author: agent, title: 'Sello digital para facturar',
                               content: 'Para timbrar facturas sube tu sello digital en Ajustes.', meta: { 'tags' => %w[timbrar factura] })
      reply_with(answer: 'Revisa tu sello digital en **Ajustes**.', article_ids: [other.id], answered: true)
      result = described_class.new(portal: portal).answer('¿Cómo timbro una factura?', rejected: [rejected])

      expect(result).to have_attributes(answered: true, article_ids: [other.id])
      expect(a_request(:post, openai).with do |req|
        prompt = JSON.parse(req.body)['messages'].last['content']
        prompt.include?("RESPUESTAS QUE NO LE SIRVIERON:\n- Ve a Ventas › Facturas.") && prompt.exclude?("[#{billing.id}]")
      end).to have_been_made
    end
  end
end
