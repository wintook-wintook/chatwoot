# Preguntas sobre mi cuenta · D6 (docs/preguntas_de_mi_cuenta_plan.md F1): el chat del Centro de ayuda de Dali, con la
# sesión del sistema, ya no lo decide una lista de palabras: UN modelo (gpt-4o, D8) con todas las herramientas elige.
#   buscar_guias      → los artículos del portal (PortalCommunity::ArticleSearch), como el chat de siempre
#   support_check, …  → revisa SU cuenta con sus permisos (lo de PortalCommunity::SupportAnswer, que hereda)
#   necesito_empresa  → D7: solo si necesita revisar la cuenta y está en varias empresas sin elegir: se pregunta con
#                       botones y la pregunta espera en la plática (support_problem), como antes
#   no_lo_se          → no supo: answered false → hueco de guías y caso (como ChatAnswer)
# docs/mejoras_agente_soporte_plan.md (las definiciones, en PortalCommunity::DaliTools):
#   pedir_aclaracion   → pregunta con botones en vez de adivinar; no es «no supo» (ni hueco ni caso)
#   hablar_con_persona → PortalCommunity::HumanHandoff
#   mi_cuenta          → cómo está configurado algo (Support::AccountFacts)
#   diagnosticar_canal → cuál y qué le pasa (PortalCommunity::ChannelDiagnosis) y luego support_check
# Los portales de clientes no cambian (ChatAnswer, solo artículos).
class PortalCommunity::DaliAnswer < PortalCommunity::SupportAnswer
  include PortalCommunity::DaliToolRunner

  Result = Struct.new(:content, :choices, :failed, :proposals, :article_ids, :answered, :support, :ticket, keyword_init: true)

  # D5: …/accounts/2/conversations/407 (la empresa sale de la liga; el número es el que ve, #407). También la que se copia
  # desde una bandeja, etiqueta, equipo o carpeta (…/accounts/2/inbox/5/conversations/407) y la de un mensaje (?messageId=9).
  CONVERSATION_LINK = %r{/accounts/(\d+)/(?:[\w%.-]+/){0,3}?conversations/(\d+)(?:\?messageId=(\d+))?}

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

    # La plática esperaba la empresa (D7): lo que escribe es la empresa; se revisa lo que había preguntado.
    # Lo que se retoma tras elegir la empresa siempre es de su cuenta (su 👎 no busca otra en las guías).
    return as_result(super).tap { |result| result.support = true } if @chat.support_problem.present?

    @asked = question
    @link = conversation_link(question)
    member = known_member
    remember(member) if member
    run(member, question, history)
  end

  private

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

  def link_rule(member)
    return '' unless @link
    return "- Pegó la liga de una conversación de una empresa a la que no pertenece: no la revises y díselo.\n" unless @link[:member]

    if member && member.account_id != @link[:account_id]
      return "- La liga es de «#{@link[:member].account.name}», pero esta plática es de «#{member.account.name}»: dile que cambie a " \
             "«#{@link[:member].account.name}» arriba del chat, en «Empresa», y te la vuelva a pegar.\n"
    end

    "- Pegó la liga de la conversación ##{@link[:number]} de esta empresa: mi_cuenta (conversacion) si pregunta cómo está; " \
      "revisar_conversacion (numero #{@link[:number]}) si algo falló o pide revisarla.\n"
  end

  # Sin decirle de qué era, al seguir la plática volvía a revisar todas las bandejas en vez de la que ya había elegido.
  def session_rule(session)
    return '' unless session&.open?

    "- Ya hay una revisión abierta (session_id #{session.id}) de: «#{session.problem.to_s.squish.truncate(200)}». Si sigue hablando de " \
      "eso, es de lo MISMO (la misma bandeja, campaña o conversación): no revises las demás ni repitas lo que ya le dijiste.\n"
  end

  # 23/12/2026: lo que en la guía es solo del Administrador (un área completa la avisa el sistema: GuideAccess).
  def role_rule(member)
    return '' if member&.administrator? || memberships.all?(&:administrator?)

    who = member ? 'NO es Administrador de esta empresa' : 'no es Administrador en todas sus empresas'
    "- #{@user.name} #{who}. Si «quien_puede» de la guía dice que justo lo que pregunta es solo del Administrador o pide un " \
      'permiso, explícale cómo se hace y dile quién puede hacerlo. Si «acceso» no es full, el sistema ya agrega ese aviso: ' \
      "no lo escribas tú.\n"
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
    tools = member && tools_for(member, text)
    messages = [{ role: 'system', content: system_prompt(member) }, *history_messages(history), { role: 'user', content: text.to_s }]
    choices = []
    content = rounds(messages, tools, choices)
    return @ask if @ask

    finish(content, tools, choices)
  end

  def finish(content, tools, choices)
    session = tools&.support_session_used
    @chat.update!(support_session_id: session.id) if session
    return unavailable if content.blank?

    content = @guides.with_access_notice(@guides.with_links(content))
    suggestions = tools ? tools.support_final_suggestions(choices.uniq).first(Assistant::SupportTools::SUPPORT_MAX_SUGGESTIONS) : []
    Result.new(content: content, choices: suggestions, proposals: @proposals, article_ids: @guides.cited(content),
               answered: !@unknown, support: @support.present?)
  end

  def rounds(messages, tools, choices)
    MAX_ROUNDS.times do
      message = complete(messages)
      return nil unless message

      calls = message['tool_calls']
      return message['content'] if calls.blank?

      messages << message.slice('role', 'content', 'tool_calls')
      calls.each { |call| messages << use_tool(call, tools, choices) }
      return nil if @ask
    end
    nil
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

  def definitions = PortalCommunity::DaliTools.for(@member)

  def system_prompt(member)
    session = @chat.support_session
    company = member ? "de la empresa «#{member.account.name}»" : 'que aún no elige empresa'
    <<~PROMPT
      Eres Dali, de Kontrolya, en el chat del Centro de ayuda. Hablas con #{@user.name}, #{company}. Responde en español
      de México, con tú, breve y claro, en Markdown sencillo (sin tablas, sin HTML, sin títulos con #).
      Tú decides qué hacer con cada mensaje:
      - Dudas de USO (cómo se hace, dónde está, qué es): usa buscar_guias y contesta SOLO con lo que digan las guías (si no
        traen los pasos, no los supongas). No
        escribas ligas: termina SIEMPRE con [guía: ID] (así, tal cual, con el id de la guía
        que usaste) y el sistema pone la liga; no escribas «consulta la guía aquí». Las «soluciones de usuarios» no son oficiales: dilas como «otros usuarios
        comentan que…».
      - CÓMO ESTÁ configurado algo de SU cuenta (sus usuarios, un canal, una conversación, una campaña, un Agente IA, sus
        equipos o etiquetas; qué tiene, cuáles, cuántos): mi_cuenta, y contesta con lo que trae. Nunca lo mandes a
        Configuración sin consultar primero.
      - Un canal que NO FUNCIONA: diagnosticar_canal, siempre, aunque no diga cuál: ella pregunta lo que falte.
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
      - Si quiere revisar otra empresa, dile que la cambie arriba del chat, en «Empresa».
      - Nunca pidas contraseñas, tarjetas ni otros datos personales.
      - Escriben rápido y con faltas («contar un cuanta de correo» = conectar una cuenta de correo): entiende la intención y
        busca con las palabras correctas. En las guías, conectar una cuenta o canal de correo, WhatsApp, etc. es «agregar
        bandeja de entrada de correo / WhatsApp»; «mi perfil» es otra cosa. Si las guías no lo traen, busca otra vez con otras palabras antes de rendirte.
      #{session_rule(session).chomp}
      #{link_rule(member).chomp}
      #{role_rule(member).chomp}
      #{"- Está leyendo la guía «#{@article.title}»: «esto» o «aquí» se refiere a ella." if @article}

      #{Assistant::PromptRules::SUPPORT if member}
      Ahora: #{Time.current.in_time_zone(@zone).strftime('%d/%m/%Y %H:%M')} (zona #{@zone.tzinfo.name}).
    PROMPT
  end
end
