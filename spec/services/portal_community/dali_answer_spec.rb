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

  # docs/dali_terceros_y_correo_plan.md §9
  it '«Meta me tiene limitado» no se contesta sin revisar su cuenta; se le pide una vez' do
    replies.push(text_reply('No tengo información.'), tool_reply('support_check', { checks: ['channel'] }), text_reply('Falta aprobar el nombre.'))
    expect(service.answer('Meta me tiene limitado el envío').content).to eq('Falta aprobar el nombre.')
    expect(sent.second[:messages].last[:content]).to eq(PortalCommunity::DaliGrounding::REVIEW_FIRST)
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
      expect(prompt).to include('conversación #407 de esta empresa', 'numero 407')
    end

    it 'de una empresa ajena: no la revisa' do
      service.answer("revisa /app/accounts/#{kontrolya.id}/conversations/9")
      expect(prompt).to include('no pertenece')
      expect(prompt).not_to include('numero 9')
    end

    it 'con varias empresas, la de la liga es la empresa (no pregunta)' do
      beta = create(:account, name: 'Beta')
      create(:account_user, account: beta, user: user)
      service.answer("¿por qué no contestó? /app/accounts/#{beta.id}/conversations/12")
      expect(chat.reload.support_account_id).to eq(beta.id)
      expect(offered).to include('support_check')
      expect(offered).not_to include('necesito_empresa')
    end
  end

  it 'lo que no cubre ninguna revisión: no inventa el dato y da el «dónde» (D3); contesta lo que preguntó' do
    replies.push(text_reply('No puedo contarlos; míralos en Contactos.'))
    service.answer('¿cuántos contactos tengo?')
    expect(sent.first[:messages].first[:content]).to include('NO inventes el dato', 'no solo si hay fallas')
  end

  describe 'mejoras del agente de soporte (docs/mejoras_agente_soporte_plan.md)' do
    it 'F1: si no entiende, pregunta con botones y no cuenta como «no supo»' do
      replies.push(tool_reply('pedir_aclaracion', { pregunta: '¿Usuarios o Agentes IA?', opciones: ['Usuarios', 'Agentes IA'] }))
      expect(service.answer('lista de agentes'))
        .to have_attributes(content: '¿Usuarios o Agentes IA?', choices: ['Usuarios', 'Agentes IA'], answered: true, support: true)
      expect(sent.size).to eq(1)
    end

    describe 'los botones llevan nombres que existen' do
      def clarify(question, *options) = tool_reply('pedir_aclaracion', { pregunta: question, opciones: options })
      def api(name) = create(:channel_api, account: acme).inbox.update!(name: name)
      def told_model = JSON.parse(sent.last[:messages].last[:content])['error']

      it '«Canal 1 | Canal 2»: pregunta con los canales de su cuenta' do
        %w[App Portal].each { |name| api(name) }
        replies.push(clarify('¿Cuál canal quieres que revise?', 'Canal 1', 'Canal 2', 'Otro'))
        expect(service.answer('dame detalles de ese canal')).to have_attributes(choices: %w[App Portal], content: include('¿Cuál'))
      end

      it 'si solo tiene uno, no pregunta: contesta de ese' do
        api('App')
        replies.push(clarify('¿Cuál canal quieres que revise?', 'Canal 1', 'Canal 2'), text_reply('App está activo.'))
        expect(service.answer('dame detalles de ese canal')).to have_attributes(content: 'App está activo.')
        expect(told_model).to include('«App»')
      end

      it 'los de verdad y los tipos de canal se respetan' do
        %w[App Portal].each { |name| api(name) }
        replies.push(clarify('¿Cuál canal quieres ver?', 'App', 'Otro'))
        expect(service.answer('ese canal').choices).to eq(%w[App Otro])
        replies.push(clarify('¿Cuál canal quieres conectar?', 'WhatsApp', 'Mercado Libre'))
        expect(service.answer('quiero conectar uno').choices).to eq(['WhatsApp', 'Mercado Libre'])
      end

      it 'otras cosas: primero que consulte; si insiste, sin esos botones. Un nombre así que sí existe, se queda' do
        create(:team, account: acme, name: 'equipo 1')
        replies.push(clarify('¿Cuál agente?', 'Agente 1', 'Agente 2'), clarify('¿Cuál agente?', 'Agente 1', 'Agente 2'))
        expect(service.answer('mi agente').choices).to eq([])
        expect(told_model).to include('Agente 1')
        replies.push(clarify('¿Cuál equipo?', 'Equipo 1', 'Otro'))
        expect(service.answer('mi equipo').choices).to eq(['Equipo 1', 'Otro'])
      end
    end

    it 'F3: mi_cuenta trae la configuración; lo que no puede ver le llega al modelo como error' do
      replies.push(tool_reply('mi_cuenta', { tema: 'usuarios' }), text_reply('Solo tú: Pedro.'))
      expect(service.answer('dame la lista de usuarios')).to have_attributes(content: 'Solo tú: Pedro.', support: true)
      expect(JSON.parse(sent.last[:messages].last[:content])['lista'].first).to include('nombre' => 'Pedro')
    end

    it 'F7: un canal que no funciona: pregunta cuál, luego qué le pasa, y revisa esa bandeja' do
      create(:channel_api, account: acme).inbox.update!(name: 'App')
      create(:channel_api, account: acme).inbox.update!(name: 'Portal')
      replies.push(tool_reply('diagnosticar_canal'))
      expect(service.answer('mi canal no funciona')).to have_attributes(content: include('¿Cuál'), choices: %w[App Portal])
      expect(chat.reload.support_session).to be_nil
    end

    it 'F7: con la bandeja y el síntoma corre la revisión de soporte' do
      create(:channel_api, account: acme).inbox.update!(name: 'App')
      replies.push(tool_reply('diagnosticar_canal', { canal: 'App', sintoma: 'no_recibe' }), text_reply('Está conectada.'))
      expect(service.answer('no me llegan mensajes en App')).to have_attributes(content: 'Está conectada.', support: true)
      expect(JSON.parse(sent.last[:messages].last[:content])['reports'].pluck('check')).to eq(%w[channel system])
      expect(chat.reload.support_session.problem).to eq('App: No me llegan mensajes')
    end

    it 'una conversación con un error: la revisa toda, con sus mensajes, en su propia revisión' do
      inbox = create(:channel_api, account: acme).inbox
      conversation = create(:conversation, account: acme, inbox: inbox)
      marked = create(:message, account: acme, inbox: inbox, conversation: conversation, message_type: :incoming, content: 'No me llegó')
      old = SupportSession.open!(account: acme, user: user, source: 'portal', problem: 'App: No me llegan mensajes')
      chat.update!(support_session: old)
      replies.push(tool_reply('revisar_conversacion', { numero: conversation.display_id, error: 'no le llegó' }), text_reply('Fue el canal.'))

      service.answer("mira /app/accounts/#{acme.id}/inbox/#{inbox.id}/conversations/#{conversation.display_id}?messageId=#{marked.id} no le llegó")
      result = JSON.parse(sent.last[:messages].last[:content])
      expect(result['reports'].first).to include('check' => 'conversation')
      expect(result.dig('conversation_log', 'mensajes').last).to include('texto' => 'No me llegó', 'senalado' => true)
      session = chat.reload.support_session
      expect(session).not_to eq(old)
      expect(session.problem).to eq("Conversación ##{conversation.display_id}: no le llegó")
      expect(session.attributes.to_json).not_to include('No me llegó')
    end

    it 'F4: se revisó y nada salió mal: botón para hablar con una persona, si se puede' do
      replies.push(tool_reply('support_check', { checks: ['screen'] }), text_reply('No lo puedo revisar.'),
                   tool_reply('support_check', { checks: ['screen'] }), text_reply('No lo puedo revisar.'))
      expect(service.answer('mi gráfica suma mal').choices).to eq([])
      allow(portal).to receive(:chat_case_enabled?).and_return(true)
      expect(I18n.with_locale(:es) { service.answer('mi gráfica suma mal') }.choices).to eq(['Hablar con una persona'])
      expect(sent.first[:messages].first[:content]).to include('ninguna revisión comprueba cálculos')
    end

    it 'F4: sabe que solo puede ver su única empresa' do
      replies.push(text_reply('No puedo ver los datos de Beta.'))
      service.answer('¿cuántas campañas tiene Beta?')
      expect(sent.first[:messages].first[:content]).to include('Solo puedes ver «Acme»', 'NO consultes nada')
    end

    it 'F4: lo que no puede revisar lo dice y pregunta con botones, de una vez' do
      allow(portal).to receive(:chat_case_enabled?).and_return(true)
      replies.push(tool_reply('hablar_con_persona', { motivo: 'no puedo comprobar esa suma' }))
      result = I18n.with_locale(:es) { service.answer('mi gráfica suma mal') }
      expect(result).to have_attributes(content: start_with("No puedo comprobar esa suma.\n\n¿Le paso"), choices: ['Sí, pásala', 'No, sigo aquí'])
    end

    it 'si no se puede pasar a una persona, el modelo lo sabe' do
      replies.push(tool_reply('hablar_con_persona'), text_reply('Ahora no puedo pasarte.'))
      expect(service.answer('quiero hablar con una persona').content).to eq('Ahora no puedo pasarte.')
    end
  end

  describe 'resultados de campañas y no inventar (docs/dali_resultados_campanas_plan.md)' do
    it 'si pide la lista, el sistema pone la liga al final' do
      results = instance_double(Support::CampaignResults, one: { fallidos: 3 }, failed_link: 'https://x.test/lista')
      allow(Support::CampaignResults).to receive(:new).and_return(results)
      replies.push(tool_reply('resultados_campanas', { campana: '797', lista: true }), text_reply('Son 3.'))
      result = service.answer('pásame la lista de los que no se entregaron de la 797')
      expect(result.content).to start_with('Son 3.').and end_with('(https://x.test/lista)')
      expect(result.support).to be(true)
    end

    it 'dio nombres sin consultar: se le pide consultar, una sola vez' do
      replies.push(text_reply("1. Juan\n2. Ana"), tool_reply('mi_cuenta', { tema: 'usuarios' }), text_reply('Es 1: Pedro.'))
      expect(service.answer('¿cuáles son mis usuarios?').content).to eq('Es 1: Pedro.')
      expect(sent[1][:messages].last).to include(content: described_class::CHECK_FIRST)
    end

    it 'si insiste sin consultar, no se queda dando vueltas; y sin datos no se le pide' do
      replies.push(text_reply('Son 7.'), text_reply('Son 7.'))
      expect(service.answer('¿cuántos dijiste?').content).to eq('Son 7.')
      expect(sent.size).to eq(2)
      replies.push(text_reply('¡De nada!'))
      expect(service.answer('gracias').content).to eq('¡De nada!')
      expect(sent.size).to eq(3)
    end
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

    it 'escribir el nombre de la empresa la elige, y «en qué empresas estoy» no la pregunta' do
      replies.push(tool_reply('mi_cuenta', { tema: 'mis_empresas' }), text_reply('En Acme y Beta.'), text_reply('Listo.'))
      expect(service.answer('¿en qué cuentas estoy?').content).to eq('En Acme y Beta.')
      service.answer('beta')
      expect(chat.reload.support_account.name).to eq('Beta')
    end

    it 'si intenta revisar sin empresa, también la pregunta' do
      replies.push(tool_reply('support_check', { checks: ['channel'] }))
      expect(I18n.with_locale(:es) { service.answer('revisa mis canales') }).to have_attributes(choices: %w[Acme Beta])
    end
  end
end
