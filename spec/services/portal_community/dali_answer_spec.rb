require 'rails_helper'

# docs/preguntas_de_mi_cuenta_plan.md F1 (D6): en el chat del Centro de ayuda de Dali un solo modelo decide entre las
# guías y revisar la cuenta. OpenAI simulado: cada respuesta del modelo sale de `replies`.
RSpec.describe PortalCommunity::DaliAnswer do
  let(:kontrolya) { create(:account) }
  let(:portal) { create(:portal, slug: Assistant::GuidePublisher.portal_slug, account: kontrolya, config: { allowed_locales: %w[es] }) }
  let(:acme) { create(:account, name: 'Acme') }
  let(:user) { create(:user, account: acme, role: :administrator, name: 'Pedro') }
  let(:chat) { portal.portal_chats.create!(account: kontrolya, visitor_key: "u#{user.id}", user_id: user.id) }
  let(:service) { described_class.new(portal: portal, chat: chat, user: user) }
  let(:replies) { [] }
  let(:sent) { [] }
  let!(:guide) do
    create(:article, portal: portal, account: kontrolya, author: create(:user, account: kontrolya), title: 'Conectar WhatsApp',
                     content: 'Para conectar tu WhatsApp ve a Configuración › Bandejas de Entrada › Agregar bandeja.',
                     meta: { 'tags' => %w[whatsapp conectar bandeja] })
  end

  def text_reply(content) = { 'role' => 'assistant', 'content' => content }

  def tool_reply(name, args = {})
    { 'role' => 'assistant', 'content' => nil,
      'tool_calls' => [{ 'id' => "c#{name}", 'type' => 'function', 'function' => { 'name' => name, 'arguments' => args.to_json } }] }
  end

  def offered(index = 0) = sent[index][:tools].map { |tool| tool[:function][:name] }

  before do
    allow(Kontrolya::AiTrial).to receive(:platform_key).and_return('sk-test')
    allow(service).to receive(:post_raw) do |_key, body|
      sent << body.deep_dup
      { 'choices' => [{ 'message' => replies.shift }] } if replies.any?
    end
    allow(Sidekiq::ProcessSet).to receive(:new).and_return([{ 'queues' => Support::Checks::System::QUEUES.keys }])
    allow(Sidekiq::Queue).to receive(:new).and_return(instance_double(Sidekiq::Queue, latency: 0, size: 0))
  end

  it 'solo en el portal de Dali y con sesión' do
    expect(described_class.applies?(portal, user)).to be(true)
    expect(described_class.applies?(portal, nil)).to be(false)
    other = create(:portal, slug: 'otro', account: kontrolya, config: { allowed_locales: %w[es] })
    expect(described_class.applies?(other, user)).to be(false)
  end

  it 'una duda de uso: busca en las guías y la guía citada queda como fuente (no es de soporte)' do
    url = "/hc/#{portal.slug}/articles/#{guide.slug}"
    replies.push(tool_reply('buscar_guias', { texto: 'conectar whatsapp' }),
                 text_reply("Ve a Configuración › Bandejas de Entrada › Agregar bandeja.\n[guía: #{guide.id}]"))

    result = service.answer('¿Cómo conecto mi WhatsApp?')
    expect(result).to have_attributes(article_ids: [guide.id], answered: true, support: false, failed: nil)
    expect(result.content).to eq("Ve a Configuración › Bandejas de Entrada › Agregar bandeja.\n\n" \
                                 "#{I18n.t('portal_community.chat.read_more', link: "[Conectar WhatsApp](#{url})")}")
    expect(offered).to include('buscar_guias', 'support_check', 'no_lo_se')
    guides = JSON.parse(sent.last[:messages].last[:content])['articulos']
    expect(guides.first).to include('id' => guide.id, 'titulo' => 'Conectar WhatsApp')
    expect(chat.reload.support_session).to be_nil
  end

  describe 'el rol de quien pregunta (GuideAccess)' do
    before do
      guide.update!(content: "#{guide.content}\n\n## Quién puede\nSolo el Administrador.", meta: guide.meta.merge('areas' => ['settings']))
      replies.push(tool_reply('buscar_guias', { texto: 'conectar whatsapp' }), text_reply("Ve a Bandejas. [guía: #{guide.id}]"))
    end

    def answer = I18n.with_locale(:es) { service.answer('¿Cómo conecto mi WhatsApp?') }

    it 'un agente recibe los pasos, la liga y el aviso; sigue contando como contestada' do
      user.account_users.first.update!(role: :agent)
      result = answer
      expect(result.content).to start_with('Ve a Bandejas.').and include('Más detalle').and include('la hace un Administrador')
      expect(result).to have_attributes(answered: true, article_ids: [guide.id])
      expect(sent.first[:messages].first[:content]).to include('NO es Administrador')
      expect(JSON.parse(sent.last[:messages].last[:content])['articulos'].first)
        .to include('acceso' => 'none').and(satisfy { |hit| !hit.key?('quien_puede') })
    end

    it 'si entra a esa área, el modelo recibe quién puede hacer cada cosa' do
      user.account_users.first.update!(role: :agent)
      guide.update!(meta: guide.meta.merge('areas' => ['clients']))
      expect(answer.content).not_to include('Ojo')
      expect(JSON.parse(sent.last[:messages].last[:content])['articulos'].first)
        .to include('acceso' => 'full', 'quien_puede' => 'Solo el Administrador.')
    end

    it 'al Administrador no se le avisa' do
      expect(answer.content).not_to include('Ojo')
      expect(sent.first[:messages].first[:content]).not_to include('Administrador de esta empresa')
    end

    it 'con varias empresas sin elegir, depende de cada una y no se le pregunta cuál' do
      create(:account_user, account: create(:account), user: user, role: :agent)
      expect(answer.content).to include('donde eres Administrador')
      expect(chat.reload.support_account_id).to be_nil
    end
  end

  it 'una pregunta de su cuenta (la #79): revisa con soporte antes de contestar' do
    replies.push(tool_reply('support_check', { checks: ['channel'] }), text_reply('Tienes una bandeja de WhatsApp: «Ventas».'))

    result = service.answer('Cuales son mis cales de whatsapp')
    expect(result).to have_attributes(content: 'Tienes una bandeja de WhatsApp: «Ventas».', answered: true, support: true, article_ids: [])
    expect(chat.reload.support_session).to have_attributes(account_id: acme.id, source: 'portal')
    expect(sent.first[:messages].first[:content]).to include('REVISA su cuenta', '«Acme»')
  end

  it 'no supo: answered false (hueco y caso en el controlador)' do
    replies.push(tool_reply('buscar_guias', { texto: 'facturas sat' }), tool_reply('no_lo_se'),
                 text_reply('No tengo esa información.'))

    expect(service.answer('¿Cómo timbro con el SAT?')).to have_attributes(answered: false, support: false)
  end

  it 'sin respuesta de OpenAI: falla (no es hueco)' do
    expect(service.answer('hola')).to have_attributes(failed: true, answered: false)
  end

  describe 'una liga a una conversación (D5)' do
    def prompt = sent.first[:messages].first[:content]

    before { replies.push(text_reply('Listo.')) }

    it 'de su empresa: le pide revisar esa conversación' do
      service.answer("revisa esta conversacion /app/accounts/#{acme.id}/conversations/407")
      expect(prompt).to include('conversación #407 de esta empresa', 'conversation 407')
    end

    it 'de una empresa ajena: no la revisa' do
      service.answer("revisa /app/accounts/#{kontrolya.id}/conversations/9")
      expect(prompt).to include('no pertenece')
      expect(prompt).not_to include('conversation 9')
    end

    it 'con varias empresas, la de la liga es la empresa (no pregunta)' do
      beta = create(:account, name: 'Beta')
      create(:account_user, account: beta, user: user)
      service.answer("¿por qué no contestó? /app/accounts/#{beta.id}/conversations/12")
      expect(chat.reload.support_account_id).to eq(beta.id)
      expect(offered).to include('support_check')
      expect(offered).not_to include('necesito_empresa')
    end

    it 'de otra empresa suya distinta a la de la plática: le dice que use «Nueva conversación»' do
      beta = create(:account, name: 'Beta')
      create(:account_user, account: beta, user: user)
      chat.update!(support_account_id: acme.id)
      service.answer("/app/accounts/#{beta.id}/conversations/12")
      expect(prompt).to include('La liga es de «Beta», pero esta plática es de «Acme»')
    end
  end

  it 'lo que no cubre ninguna revisión: no inventa el dato y da el «dónde» (D3); contesta lo que preguntó' do
    replies.push(text_reply('No puedo contarlos; míralos en Contactos.'))
    service.answer('¿cuántos contactos tengo?')
    expect(sent.first[:messages].first[:content]).to include('NO inventes el dato', 'no solo si hay fallas')
  end

  describe 'con varias empresas (D7)' do
    before { create(:account_user, account: create(:account, name: 'Beta'), user: user) }

    it 'una duda de uso no pregunta la empresa' do
      replies.push(tool_reply('buscar_guias', { texto: 'campaña' }), text_reply('Las campañas se crean en Campañas.'))

      expect(service.answer('¿Qué es una campaña?')).to have_attributes(support: false, choices: [])
      expect(offered).to include('necesito_empresa')
      expect(offered).not_to include('support_check')
      expect(chat.reload.support_problem).to be_nil
    end

    it 'para revisar su cuenta pregunta la empresa con botones y, al elegir, revisa lo que había preguntado' do
      replies.push(tool_reply('necesito_empresa'))
      ask = I18n.with_locale(:es) { service.answer('¿cuáles son mis canales?') }
      expect(ask).to have_attributes(choices: %w[Acme Beta], support: true, answered: true)
      expect(chat.reload.support_problem).to eq('¿cuáles son mis canales?')
      expect(sent.size).to eq(1)

      replies.push(tool_reply('support_check', { checks: ['channel'] }), text_reply('En Acme tienes 1 bandeja.'))
      result = described_class.new(portal: portal, chat: chat, user: user).tap do |again|
        allow(again).to receive(:post_raw) do |_key, body|
          sent << body.deep_dup
          { 'choices' => [{ 'message' => replies.shift }] }
        end
      end.answer('Acme')
      expect(result).to have_attributes(content: 'En Acme tienes 1 bandeja.', support: true, answered: true)
      expect(chat.reload).to have_attributes(support_account_id: acme.id, support_problem: nil)
      expect(sent.last[:messages].find { |m| m[:role] == 'user' }[:content]).to eq('¿cuáles son mis canales?')
    end

    it 'si intenta revisar sin empresa, también la pregunta' do
      replies.push(tool_reply('support_check', { checks: ['channel'] }))
      expect(I18n.with_locale(:es) { service.answer('revisa mis canales') }).to have_attributes(choices: %w[Acme Beta])
    end
  end
end
