# Preguntas sobre mi cuenta · D6 (docs/preguntas_de_mi_cuenta_plan.md F1): el chat del Centro de ayuda de Dali, con la
# sesión del sistema, ya no lo decide una lista de palabras: UN modelo (el de SupportAnswer.chosen_model) con todas las herramientas elige.
#   buscar_guias      → los artículos del portal (PortalCommunity::ArticleSearch), como el chat de siempre
#   support_check, …  → revisa SU cuenta con sus permisos (lo de PortalCommunity::SupportAnswer, que hereda)
#   necesito_empresa  → D7: solo si necesita revisar la cuenta y está en varias empresas sin elegir: se pregunta con
#                       botones y la pregunta espera en la plática (support_problem), como antes
#   no_lo_se          → no supo: answered false → hueco de guías y caso (como ChatAnswer)
# docs/mejoras_agente_soporte_plan.md (las definiciones, en PortalCommunity::DaliTools):
#   pedir_aclaracion   → pregunta con botones en vez de adivinar; no es «no supo» (ni hueco ni caso)
#   hablar_con_persona → PortalCommunity::HumanHandoff
#   cambiar_empresa    → PortalCommunity::CompanyOffer (docs/soporte_eficiente_plan.md F2)
#   mi_cuenta          → cómo está configurado algo (Support::AccountFacts)
#   resultados_campanas → cuánto se entregó y por qué no (Support::CampaignResults, docs/dali_resultados_campanas_plan.md)
#   diagnosticar_canal → cuál y qué le pasa (PortalCommunity::ChannelDiagnosis) y luego support_check
# Los portales de clientes no cambian (ChatAnswer, solo artículos).
class PortalCommunity::DaliAnswer < PortalCommunity::SupportAnswer
  include PortalCommunity::DaliToolRunner
  include PortalCommunity::DaliOptions
  include PortalCommunity::DaliAccountTools
  include PortalCommunity::DaliDeepReview
  include PortalCommunity::DaliGrounding
  include PortalCommunity::DaliPromptRules

  Result = Struct.new(:content, :choices, :failed, :proposals, :article_ids, :answered, :support, :ticket, :channel_test, :investigation,
                      keyword_init: true)

  # D5: …/accounts/2/conversations/407 (la empresa sale de la liga; el número es el que ve, #407). También la que se copia
  # desde una bandeja, etiqueta, equipo o carpeta (…/accounts/2/inbox/5/conversations/407) y la de un mensaje (?messageId=9).
  CONVERSATION_LINK = %r{/accounts/(\d+)/(?:[\w%.-]+/){0,3}?conversations/(\d+)(?:\?messageId=(\d+))?}

  RESUMED_AFTER = 6.hours

  attr_reader :article

  def self.applies?(portal, user) = portal.dali_portal? && user.present?

  def initialize(portal:, chat:, user:, zone: nil, article: nil)
    super(portal: portal, chat: chat, user: user, zone: zone)
    @article = article
    @guides = PortalCommunity::DaliGuides.new(portal, article)
  end

  # history: [PortalChatMessage] anteriores de la plática.
  def answer(question, history: [])
    handed = handoff.reply(history, question)
    return Result.new(**handed, choices: [], article_ids: [], answered: true, support: true) if handed

    ended = how_it_ended(history, question)
    return Result.new(**ended, article_ids: [], answered: true, support: true) if ended

    # La plática esperaba la empresa (D7): lo que escribe es la empresa; se revisa lo que había preguntado.
    # Lo que se retoma tras elegir la empresa siempre es de su cuenta (su 👎 no busca otra en las guías).
    return as_result(super).tap { |result| result.support = true } if @chat.support_problem.present?

    # F2: contestó a «¿Cambio a Acme?». Si aceptó, ya cambió y se contesta lo que había preguntado.
    switch = company_offer.reply(history, question)
    return Result.new(content: switch[:content], choices: [], article_ids: [], answered: true, support: true) if switch&.key?(:content)

    @switched = switch.present?
    @switched ? respond(switch[:question], []) : respond(question, history)
  end

  private

  # Contestó «Ya quedó» o «Sigue igual»: al aviso de una falla corregida (fallas conocidas, K4) o a un diagnóstico (F3).
  def how_it_ended(history, question)
    PortalCommunity::FaultReply.new(chat: @chat, user: @user).reply(history, question) || outcome.reply(history, question)
  end

  def respond(question, history)
    @asked = question
    @link = conversation_link(question)
    @just_arrived = history.empty?
    @resumed = resume!(history)
    member = known_member
    return offer_switch(@link[:member]) if member && @link&.dig(:member) && @link[:account_id] != member.account_id

    remember(member) if member
    run(member, question, history)
  end

  # Retomó una plática de hace rato: la revisión de entonces ya no vale, se hace otra (docs/soporte_eficiente_plan.md E2).
  def resume!(history)
    return false unless history.any? && history.last.created_at < RESUMED_AFTER.ago

    @chat.update!(support_session: nil)
    true
  end

  # Los que da ChatSummary, ya recortados (SupportAnswer solo toma los últimos 8).
  def history_messages(history)
    history.map { |message| { role: message.role, content: message.content.to_s.truncate(1500) } }
  end

  def handoff = @handoff ||= PortalCommunity::HumanHandoff.new(portal: @portal, chat: @chat, user: @user)

  # La de la plática, la única, la de la liga que pegó (D5) o la que escribió tal cual («Kontrolya»).
  def known_member
    memberships.find { |m| m.account_id == @chat.support_account_id } || (memberships.first if memberships.one?) ||
      @link&.dig(:member) || named_member
  end

  def named_member
    wanted = @asked.to_s.squish.downcase
    memberships.find { |m| m.account.name.to_s.squish.downcase == wanted }
  end

  # D5: la liga trae su empresa. Si es de una suya y aún no elige, es esa; si no, el prompt lo dice (link_rule).
  def conversation_link(text)
    match = CONVERSATION_LINK.match(text.to_s)
    return unless match

    { account_id: match[1].to_i, number: match[2].to_i, message: match[3]&.to_i, member: memberships.find { |m| m.account_id == match[1].to_i } }
  end

  # Lo que contesta SupportAnswer al preguntar la empresa trae su propio Result (sin fuentes): se pasa al de aquí.
  def as_result(result)
    return result if result.is_a?(Result)

    Result.new(content: result.content, choices: result.choices, failed: result.failed, proposals: result.proposals,
               article_ids: [], answered: !result.failed, support: true)
  end

  def run(member, text, history)
    @member = member
    @question_text = text
    @guides.members = member || memberships
    @summary, history = PortalCommunity::ChatSummary.context(@chat, history)
    tools = member && tools_for(member, text)
    messages = [{ role: 'system', content: system_prompt(member) }, *history_messages(history), { role: 'user', content: text.to_s }]
    choices = []
    conclude(rounds(messages, tools, choices), tools, choices)
  end

  def finish(content, tools, choices)
    session = tools&.support_session_used
    @chat.update!(support_session_id: session.id) if session
    return unavailable if content.blank?

    content = with_list_link(@guides.with_access_notice(@guides.with_links(content)))
    suggestions = tools ? tools.support_final_suggestions(choices.uniq).first(Assistant::SupportTools::SUPPORT_MAX_SUGGESTIONS) : []
    suggestions += outcome.choices(session&.reload) + person_choice(session)
    Result.new(content: content, choices: suggestions, proposals: @proposals, article_ids: @guides.cited(content),
               answered: !@unknown, support: @support.present?)
  end

  def use_tool(call, tools, choices)
    name = call.dig('function', 'name')
    if Assistant::SupportTools::SUPPORT_TOOLS.include?(name)
      return no_company(call) unless tools

      @support = true
      return super
    end

    args = JSON.parse(call.dig('function', 'arguments').presence || '{}')
    return send(REVIEWS[name], call, args, tools, choices) if REVIEWS.key?(name)

    { role: 'tool', tool_call_id: call['id'], content: own_tool(name, args).to_json }
  rescue JSON::ParserError
    { role: 'tool', tool_call_id: call['id'], content: { error: 'argumentos inválidos' }.to_json }
  end

  # Quiso revisar la cuenta sin empresa elegida: es lo mismo que necesito_empresa.
  def no_company(call)
    { role: 'tool', tool_call_id: call['id'], content: ask_for_company.to_json }
  end

  def ask_for_company
    if memberships.empty?
      @ask = Result.new(content: I18n.t('portal_community.chat.support.no_company'), choices: [], answered: true, support: true)
      return { ok: false }
    end

    @ask = as_result(ask_company(@question_text))
    { ok: true }
  end

  def unavailable
    Result.new(content: ai_unavailable_text('portal_community.chat.unavailable'), choices: [], failed: true, answered: false,
               support: @support.present?)
  end

  def complete(messages)
    key = api_key
    return nil if key.blank? || ai_blocked?

    body = { model: model, messages: messages, tools: definitions, tool_choice: 'auto', temperature: 0.2, max_tokens: MAX_TOKENS }
    post_raw(key, body)&.dig('choices', 0, 'message')
  end

  # Recién cambió: no se le vuelve a ofrecer cambiar en la misma respuesta.
  def definitions = PortalCommunity::DaliTools.for(@member, several: memberships.many? && !@switched, deep: deep_review?)

  def system_prompt(member)
    session = @chat.support_session
    company = member ? "de la empresa «#{member.account.name}»" : 'que aún no elige empresa'
    <<~PROMPT
      Eres #{@portal.chat_agent_name}, de Kontrolya, en el chat del Centro de ayuda. Hablas con #{@user.name}, #{company}. Responde en español
      de México, con tú, breve y claro, en Markdown sencillo (sin tablas, sin HTML, sin títulos con #).
      Tú decides qué hacer con cada mensaje:
      - Dudas de USO (cómo se hace, dónde está, qué es): usa buscar_guias y contesta SOLO con lo que digan las guías (si no
        traen los pasos, no los supongas). No
        escribas ligas: termina SIEMPRE con [guía: ID] (así, tal cual, con el id de la guía
        que usaste) y el sistema pone la liga; no escribas «consulta la guía aquí». Las «soluciones de usuarios» no son oficiales: dilas como «otros usuarios
        comentan que…».
      - CÓMO LE FUE a una campaña o a todas (efectividad, entregados, a quiénes no les llegó): resultados_campanas. Trae los
        números ya calculados y filtrados: no los recalcules ni mandes a la pantalla a buscarlos. De una campaña cuenta: cómo le fue, por qué falló (los
        motivos con más contactos), qué hacer y lo que falta por salir, con su advertencia si la trae. Al comparar,
        marca las que traen aviso de «muy pocos envíos»: su porcentaje dice poco. Una duda general (cuánto
        esperar para reenviar, cómo funcionan los límites o políticas de Meta) es de USO: buscar_guias, aunque se venga
        hablando de una campaña; no repitas sus resultados. Que Meta lo tenga limitado A ÉL no es una duda: diagnosticar_canal.
      - CÓMO ESTÁ configurado algo de SU cuenta (sus usuarios, un canal, una conversación, una campaña, un Agente IA, sus
        equipos o etiquetas) y CUÁNTOS o CUÁLES tiene: mi_cuenta, y contesta con lo que trae. Sí tienes acceso: nunca digas que
        no, ni lo mandes a la pantalla, sin consultar primero.
      #{CHANNEL_RULES}
      #{NOT_COVERED_RULE}
      #{OURS_RULE}
      #{GROUNDED_RULE}
      - Otra cosa que le falla (campaña, agente IA, automatización, permisos…): REVISA su cuenta con support_check ANTES de
        contestar, con el check que toque. Si no dijo cuál es y tiene varias, pregúntale con pedir_aclaracion.
      - Al contar un diagnóstico, en este orden y con sus palabras: qué SÍ funciona, qué NO funciona, POR QUÉ (la causa que
        trajo la revisión) y qué hacer. Si la revisión no encontró la causa, dilo tal cual y ofrece pasarlo a una persona.
      - Si pide hablar con una persona o que levantes un caso: hablar_con_persona (no support_offer_case).
      - Un mensaje corto («sí», «¿y dónde está eso?») se refiere a lo anterior de la plática. Si ni así se entiende, o puede
        ser dos cosas («agentes»: usuarios de su equipo o Agentes IA), usa pedir_aclaracion; no adivines ni llames no_lo_se.
      #{member ? '' : '- Para ver o revisar su cuenta primero llama necesito_empresa (está en varias empresas) y no contestes nada más. NUNCA preguntes la empresa con texto.'}
      - Si da una conversación (su liga …/conversations/N o «la conversación N»): mi_cuenta si solo pregunta cómo está o quién
        la tiene; revisar_conversacion si algo salió mal ahí o pide que la revises. Solo es válida si es de la empresa
        elegida; si no, díselo.
      - Al contestar de una conversación revisada: ubica en conversation_log el error que señala (qué mensaje, cuándo y quién
        lo mandó: el equipo, el agente IA, la campaña o una automatización); di DE DÓNDE viene la falla (el canal, la
        campaña, el agente IA, una automatización, el cliente o nadie del equipo contestó), por qué, y qué hacer. Lo que no
        tiene que ver con su error, omítelo o dilo en una línea. Si no dijo cuál es el error, cuéntale lo que encontraste y
        pregúntale si es eso. Si ni los mensajes ni los hallazgos explican el error, dilo y ofrece pasarlo a una persona.
        No repitas datos personales del cliente.
      - Si lo que pide no lo cubre mi_cuenta ni ninguna revisión (p. ej. cuántos contactos tiene), NO inventes el dato:
        dilo y dile dónde verlo, como texto (Contactos, Configuración › Bandejas de Entrada › …).
      - Con lo que traiga la consulta o la revisión, contesta lo que preguntó, no solo si hay fallas.
      - Si las guías no lo traen y no es de su cuenta, llama no_lo_se y dile con honestidad que no lo sabes. No inventes
        pantallas, botones, pasos ni datos.
      - Aquí no puedes abrir pantallas: los «dónde» escríbelos como texto.
      - Nunca pidas contraseñas, tarjetas ni otros datos personales. Si escribe una contraseña, no la uses ni la repitas: dile que la
        escriba solo en la pantalla de la bandeja y que la cambie, porque ya quedó en este chat.
      - Escriben rápido y con faltas («contar un cuanta de correo» = conectar una cuenta de correo): entiende la intención y
        busca con las palabras correctas. En las guías, conectar una cuenta o canal de correo, WhatsApp, etc. es «agregar
        bandeja de entrada de correo / WhatsApp»; «mi perfil» es otra cosa. Si las guías no lo traen, busca otra vez con otras palabras antes de rendirte.
      #{chat_rules(member, session)}
      #{"- Está leyendo la guía «#{@article.title}»: «esto» o «aquí» se refiere a ella." if @article}

      #{Assistant::PromptRules::SUPPORT if member}
      Ahora: #{Time.current.in_time_zone(@zone).strftime('%d/%m/%Y %H:%M')} (zona #{@zone.tzinfo.name}).
    PROMPT
  end
end
