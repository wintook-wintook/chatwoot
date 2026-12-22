# Preguntas sobre mi cuenta · D6 (docs/preguntas_de_mi_cuenta_plan.md F1): el chat del Centro de ayuda de Dali, con la
# sesión del sistema, ya no lo decide una lista de palabras: UN modelo (gpt-4o, D8) con todas las herramientas elige.
#   buscar_guias      → los artículos del portal (PortalCommunity::ArticleSearch), como el chat de siempre
#   support_check, …  → revisa SU cuenta con sus permisos (lo de PortalCommunity::SupportAnswer, que hereda)
#   necesito_empresa  → D7: solo si necesita revisar la cuenta y está en varias empresas sin elegir: se pregunta con
#                       botones y la pregunta espera en la plática (support_problem), como antes
#   no_lo_se          → no supo: answered false → hueco de guías y caso (como ChatAnswer)
# Los portales de clientes no cambian (ChatAnswer, solo artículos).
class PortalCommunity::DaliAnswer < PortalCommunity::SupportAnswer
  Result = Struct.new(:content, :choices, :failed, :proposals, :article_ids, :answered, :support, keyword_init: true)

  GUIDE_CHARS = 3_000
  # D5: …/accounts/2/conversations/407 (la empresa sale de la liga; el número es el que ve, #407)
  CONVERSATION_LINK = %r{/accounts/(\d+)/conversations/(\d+)}
  OWN_TOOLS = %w[buscar_guias necesito_empresa no_lo_se].freeze
  D = Assistant::ToolDefinitions
  GUIDES = D.fn('buscar_guias',
                'Busca en las guías (artículos) de este Centro de ayuda. Úsala para dudas de USO: cómo se hace algo, dónde ' \
                'está, qué es. Trae artículos con id, título, liga y texto.',
                { texto: D.str('Lo que quiere saber, en palabras de búsqueda') }, %w[texto]).freeze
  COMPANY = D.fn('necesito_empresa',
                 'Pide que elija la empresa. Úsala SOLO cuando necesites revisar su cuenta (support_check…) y todavía no ' \
                 'sabes de qué empresa es; después de llamarla no contestes nada más.', {}).freeze
  UNKNOWN = D.fn('no_lo_se',
                 'Avisa que no supiste contestar (las guías no lo traen y no es algo de su cuenta que puedas revisar). ' \
                 'Después dile con honestidad que no lo sabes.', {}).freeze

  attr_reader :article

  def self.applies?(portal, user) = portal.dali_portal? && user.present?

  def initialize(portal:, chat:, user:, zone: nil, article: nil)
    super(portal: portal, chat: chat, user: user, zone: zone)
    @article = article
    @hits = {}
  end

  # history: [PortalChatMessage] anteriores de la plática.
  def answer(question, history: [])
    # La plática esperaba la empresa (D7): lo que escribe es la empresa; se revisa lo que había preguntado.
    # Lo que se retoma tras elegir la empresa siempre es de su cuenta (su 👎 no busca otra en las guías).
    return as_result(super).tap { |result| result.support = true } if @chat.support_problem.present?

    @link = conversation_link(question)
    member = known_member
    remember(member) if member
    run(member, question, history)
  end

  private

  # La de la plática, la única, o la de la liga que pegó (D5).
  def known_member
    memberships.find { |m| m.account_id == @chat.support_account_id } || (memberships.first if memberships.one?) || @link&.dig(:member)
  end

  # D5: la liga trae su empresa. Si es de una suya y aún no elige, es esa; si no, el prompt lo dice (link_rule).
  def conversation_link(text)
    match = CONVERSATION_LINK.match(text.to_s)
    return unless match

    { account_id: match[1].to_i, number: match[2].to_i, member: memberships.find { |m| m.account_id == match[1].to_i } }
  end

  def link_rule(member)
    return '' unless @link
    return "- Pegó la liga de una conversación de una empresa a la que no pertenece: no la revises y díselo.\n" unless @link[:member]

    if member && member.account_id != @link[:account_id]
      return "- La liga es de «#{@link[:member].account.name}», pero esta plática es de «#{member.account.name}»: dile que use " \
             "«Nueva conversación» para revisarla.\n"
    end

    "- Pegó la liga de la conversación ##{@link[:number]} de esta empresa: revísala con support_check (conversation #{@link[:number]}).\n"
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

    suggestions = tools ? tools.support_final_suggestions(choices.uniq).first(Assistant::SupportTools::SUPPORT_MAX_SUGGESTIONS) : []
    Result.new(content: content, choices: suggestions, proposals: @proposals, article_ids: cited(content),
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
    { role: 'tool', tool_call_id: call['id'], content: own_tool(name, args).to_json }
  rescue JSON::ParserError
    { role: 'tool', tool_call_id: call['id'], content: { error: 'argumentos inválidos' }.to_json }
  end

  def own_tool(name, args)
    case name
    when 'buscar_guias' then guides(args['texto'])
    when 'necesito_empresa' then ask_for_company
    when 'no_lo_se' then (@unknown = true) && { ok: true }
    else { error: 'función desconocida' }
    end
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

  def guides(text)
    hits = PortalCommunity::ArticleSearch.new(@portal).search(text.to_s, prefer: @article)
    return { articulos: [], nota: 'Ninguna guía coincide.' } if hits.empty?

    { articulos: hits.map { |hit| guide_json(hit) } }
  end

  def guide_json(hit)
    @hits[hit.article.id] = hit.article
    { id: hit.article.id, titulo: hit.article.title, liga: guide_url(hit.article), abierto: hit.article.id == @article&.id,
      texto: hit.article.content.to_s.truncate(GUIDE_CHARS),
      soluciones_de_usuarios: hit.solutions.map { |solution| "#{solution[:author]}: #{solution[:text]}" } }
  end

  def guide_url(article) = "/hc/#{@portal.slug}/articles/#{article.slug}"

  # Los artículos que trajo buscar_guias y cuya liga quedó en la respuesta (fuentes del mensaje, como ChatAnswer).
  def cited(content)
    @hits.values.select { |article| content.include?(guide_url(article)) }.map(&:id)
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

  # Sin empresa no se ofrecen las de soporte: primero necesito_empresa (D7).
  def definitions
    [GUIDES, UNKNOWN] + (@member ? Assistant::SupportToolDefinitions::ALL : [COMPANY])
  end

  def system_prompt(member)
    session = @chat.support_session
    company = member ? "de la empresa «#{member.account.name}»" : 'que aún no elige empresa'
    <<~PROMPT
      Eres Dali, de Kontrolya, en el chat del Centro de ayuda. Hablas con #{@user.name}, #{company}. Responde en español
      de México, con tú, breve y claro, en Markdown sencillo (sin tablas, sin HTML, sin títulos con #).
      Tú decides qué hacer con cada mensaje:
      - Dudas de USO (cómo se hace, dónde está, qué es): usa buscar_guias y contesta SOLO con lo que digan las guías; al
        final pon la liga de la guía que usaste. Las «soluciones de usuarios» no son oficiales: dilas como «otros usuarios
        comentan que…».
      - Preguntas sobre SU cuenta (qué tiene, cuáles, cuántos, cómo está algo: «¿cuáles son mis canales de WhatsApp?»,
        «revisa mis campañas») o algo que le falla: REVISA su cuenta con las herramientas de soporte ANTES de contestar
        (support_check con el check que toque: channel, campaign, ai_agent, permission, …). Nunca lo mandes a
        Configuración sin revisar primero.
      #{member ? '' : '- Para revisar su cuenta primero llama necesito_empresa (está en varias empresas) y no contestes nada más.'}
      - Si pega una liga …/conversations/N, revisa esa conversación (support_check con conversation N: message, ai_agent o
        automation, según lo que pregunte). Solo es válida si es de la empresa elegida; si no, díselo.
      - Si lo que pide no lo cubre ninguna revisión (p. ej. cuántos contactos tiene), NO inventes el dato: dilo y dile
        dónde verlo, como texto (Contactos, Configuración › Bandejas de Entrada › …).
      - Con lo que traiga la revisión, contesta lo que preguntó (p. ej. «¿cuáles son mis canales de WhatsApp?» → la lista
        de sus bandejas de WhatsApp y cómo está cada una), no solo si hay fallas.
      - Si las guías no lo traen y no es de su cuenta, llama no_lo_se y dile con honestidad que no lo sabes. No inventes
        pantallas, botones, pasos ni datos.
      - Aquí no puedes abrir pantallas: los «dónde» escríbelos como texto.
      - Si quiere revisar otra empresa, dile que use «Nueva conversación».
      - Nunca pidas contraseñas, tarjetas ni otros datos personales.
      #{"- Ya hay una revisión abierta de un problema: session_id #{session.id}." if session&.open?}
      #{link_rule(member).chomp}
      #{"- Está leyendo la guía «#{@article.title}»: «esto» o «aquí» se refiere a ella." if @article}

      #{Assistant::PromptRules::SUPPORT if member}
      Ahora: #{Time.current.in_time_zone(@zone).strftime('%d/%m/%Y %H:%M')} (zona #{@zone.tzinfo.name}).
    PROMPT
  end
end
