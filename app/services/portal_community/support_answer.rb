# Agente de soporte · F9 (docs/agente_soporte_plan.md): «algo no me funciona» en el chat del Centro de ayuda de Dali.
#
# Solo en el portal de Dali y con la sesión del panel (PortalCommunity::Visitor con user_id). Entra cuando escribe un
# problema (Support::ProblemText), cuando la plática espera que elija la empresa o cuando hay una revisión abierta.
#   1. ¿Qué empresa? (D2) Si está en varias, se pregunta con un botón por empresa; el problema espera en la plática.
#   2. Con la empresa: sus permisos ahí (Access::Grant) y las mismas herramientas que Dali en el panel
#      (Assistant::SupportTools), con el modelo elegido en Súper Administrador. La revisión (SupportSession, source 'portal') queda en la plática.
#   3. F23 (D17a): si la revisión ofrece arreglos, la respuesta trae sus tarjetas (Result#proposals); se confirman en
#      Public::Api::V1::Portals::ChatFixesController.
# Llave: la de Kontrolya, como el resto del chat del portal de Dali (PortalCommunity::ChatAnswer).
class PortalCommunity::SupportAnswer < Cases::Ai::BaseService
  Result = Struct.new(:content, :choices, :failed, :proposals, keyword_init: true)

  MODEL = 'gpt-6-luna'.freeze # de fábrica: ganó la medición (docs/cambio_modelos_openai_plan.md M1)
  MODEL_CONFIG = 'SUPPORT_CHAT_MODEL'.freeze
  MODELS = %w[gpt-6-luna gpt-6.1-terra gpt-6.2-sol gpt-4o].freeze
  EFFORT = 'low'.freeze # medido el 31/12/2026: sin razonar, Luna dijo «quedó resuelto» sin comprobarlo (solo los gpt-6)
  MAX_ROUNDS = 5
  MAX_TOKENS = 700
  HISTORY = 8
  MAX_COMPANIES = 8

  # El que eligió Kontrolya en Súper Administrador › Configuración › «Modelo de Dali Soporte».
  def self.chosen_model = GlobalConfigService.load(MODEL_CONFIG, nil).presence_in(MODELS) || MODEL

  def self.applies?(portal, chat, user, question)
    return false unless portal.dali_portal? && user

    chat.support_problem.present? || chat.support_session&.open? || Support::ProblemText.match?(question)
  end

  def initialize(portal:, chat:, user:, zone: nil)
    super(account: portal.account)
    @portal = portal
    @chat = chat
    @user = user
    @zone = zone || ActiveSupport::TimeZone['America/Mexico_City']
  end

  # history: [PortalChatMessage] anteriores de la plática.
  def answer(question, history: [])
    membership = company_for(question)
    return membership if membership.is_a?(Result)

    problem = @chat.support_problem.presence
    @chat.update!(support_problem: nil) if problem
    run(membership, problem || question, problem ? [] : history)
  end

  protected

  def model = @model ||= self.class.chosen_model

  def api_key
    return @api_key if defined?(@api_key)

    @api_key = Kontrolya::AiTrial.platform_key.presence ||
               @portal.account.hooks.find_by(app_id: 'openai', status: 'enabled')&.settings&.dig('api_key').presence
  end

  private

  def memberships
    @memberships ||= PortalCommunity::CompanySwitch.members(@user)
  end

  # La empresa de la plática; si no hay: la única, la que eligió (botón o nombre) o se pregunta.
  def company_for(question)
    chosen = memberships.find { |member| member.account_id == @chat.support_account_id } || new_choice(question)
    return remember(chosen) if chosen
    return Result.new(content: I18n.t('portal_community.chat.support.no_company'), choices: []) if memberships.empty?

    ask_company(question)
  end

  def new_choice(question)
    return memberships.first if memberships.one?

    pick(question) if @chat.support_problem.present?
  end

  def ask_company(question)
    @chat.update!(support_problem: @chat.support_problem.presence || question.to_s.truncate(SupportSession::PROBLEM_MAX))
    Result.new(content: I18n.t('portal_community.chat.support.which_company'),
               choices: memberships.first(MAX_COMPANIES).map { |member| member.account.name })
  end

  def pick(text)
    wanted = text.to_s.squish.downcase
    memberships.find { |member| member.account.name.to_s.squish.downcase == wanted } ||
      memberships.find { |member| wanted.length >= 3 && member.account.name.to_s.downcase.include?(wanted) }
  end

  def remember(member)
    @chat.update!(support_account_id: member.account_id) if @chat.support_account_id != member.account_id
    member
  end

  # ---- la plática con el modelo y las herramientas de soporte ----
  def run(member, text, history)
    tools = tools_for(member, text)
    messages = [{ role: 'system', content: system_prompt(member) }, *history_messages(history), { role: 'user', content: text.to_s }]
    choices = []
    content = rounds(messages, tools, choices)
    session = tools.support_session_used
    @chat.update!(support_session_id: session.id) if session
    return Result.new(content: ai_unavailable_text('portal_community.chat.unavailable'), choices: [], failed: true) if content.blank?

    Result.new(content: content, proposals: @proposals,
               choices: tools.support_final_suggestions(choices.uniq).first(Assistant::SupportTools::SUPPORT_MAX_SUGGESTIONS))
  end

  def tools_for(member, text)
    Assistant::Tools.new(account: member.account, user: @user, grant: Access::Grant.for(member), zone: @zone).tap do |tools|
      tools.turn = { question: text.to_s }
      tools.support_source = 'portal'
    end
  end

  def rounds(messages, tools, choices)
    MAX_ROUNDS.times do
      message = complete(messages)
      return nil unless message

      calls = message['tool_calls']
      return message['content'] if calls.blank?

      messages << message.slice('role', 'content', 'tool_calls')
      calls.each { |call| messages << use_tool(call, tools, choices) }
    end
    nil
  end

  def use_tool(call, tools, choices)
    name = call.dig('function', 'name')
    args = JSON.parse(call.dig('function', 'arguments').to_s)
    args['session_id'] ||= open_session_id
    outcome = Assistant::SupportTools::SUPPORT_TOOLS.include?(name) ? tools.call(name, args) : { result: { error: 'función desconocida' } }
    choices.concat(Array(outcome[:suggestions]))
    # F23: tarjetas «Arreglar» (D17a), con la empresa de la plática (solo en el servidor, como la ficha)
    (@proposals ||= []).concat(Array(outcome[:proposals]).map { |fix| fix.merge('account_id' => @chat.support_account_id) })
    { role: 'tool', tool_call_id: call['id'], content: outcome[:result].to_json }
  rescue JSON::ParserError
    { role: 'tool', tool_call_id: call['id'], content: { error: 'argumentos inválidos' }.to_json }
  end

  def open_session_id = (@chat.support_session.id if @chat.support_session&.open?)

  def complete(messages)
    key = api_key
    return nil if key.blank? || ai_blocked?

    body = { model: model, messages: messages, tools: Assistant::SupportToolDefinitions::ALL, tool_choice: 'auto',
             temperature: 0.2, max_tokens: MAX_TOKENS }
    post_raw(key, body)&.dig('choices', 0, 'message')
  end

  def post_raw(key, body)
    url, body = Kontrolya::OpenaiRequest.build(body.merge(reasoning_effort: EFFORT))
    http = Net::HTTP.new(URI(url).host, 443).tap do |client|
      client.use_ssl = true
      client.read_timeout = READ_TIMEOUT
    end
    request = Net::HTTP::Post.new(URI(url), 'Authorization' => "Bearer #{key}", 'Content-Type' => 'application/json')
    request.body = body.to_json
    response = http.request(request)
    ai_health(response)
    return Kontrolya::OpenaiRequest.reply(JSON.parse(response.body)) if response.is_a?(Net::HTTPSuccess)

    log_failure(response, body['model'])
  rescue StandardError => e
    Rails.logger.error("[PortalSupport] OpenAI error: #{e.message}")
    nil
  end

  # Solo el código: el cuerpo puede repetir lo que se mandó.
  def log_failure(response, model)
    Rails.logger.error("[PortalSupport] OpenAI HTTP #{response.code} con #{model}: #{response.body.to_s[/"code":\s*"([\w.-]+)"/, 1]}")
    nil
  end

  def history_messages(history)
    history.last(HISTORY).map { |message| { role: message.role, content: message.content.to_s.truncate(1500) } }
  end

  def system_prompt(member)
    session = @chat.support_session
    <<~PROMPT
      Eres #{@portal.chat_agent_name}, de Kontrolya, en el chat del Centro de ayuda. Hablas con #{@user.name}, de la empresa
      «#{member.account.name}». Responde en español de México, con tú, breve y claro (texto, sin tarjetas).
      - Aquí no puedes abrir pantallas: los «dónde» escríbelos como texto (Configuración › Bandejas de Entrada › …).
      - Si quiere revisar otra empresa, dile que la cambie arriba del chat, en «Empresa».
      - Si pregunta cómo se usa algo (no algo que falla), dile que lo pregunte en una nueva conversación del chat o lo
        busque en las guías de este Centro de ayuda.
      #{"- Ya hay una revisión de este problema: session_id #{session.id}." if session&.open?}

      #{Assistant::PromptRules::SUPPORT}
      Ahora: #{Time.current.in_time_zone(@zone).strftime('%d/%m/%Y %H:%M')} (zona #{@zone.tzinfo.name}).
    PROMPT
  end
end
