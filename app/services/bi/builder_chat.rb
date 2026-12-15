# frozen_string_literal: true

# Tablero de control — Dali · Constructor › Tableros (Plan-Informes-BI BI1). Platica con el Administrador para armar su
# tablero preguntando «¿qué quieres controlar?» (no «¿qué gráfica?»): encuentra la métrica en el catálogo, la prueba
# con datos reales, propone la meta (la del presupuesto, la sugerida con la historia o una regla sin meta) y qué hacer en
# cada color. El indicador probado queda abajo en el panel; el Administrador lo agrega al tablero que está editando
# («Agregar a este tablero»). Lo que no
# existe lo anota en «Lo que pediste y no hay» (bi_requests, casos B, C y D). Nunca inventa números: los da el sistema.
#
# La plática y el indicador en prueba viven en Redis por usuario (7 días): Bi::BuilderChat.state(account, user).
class Bi::BuilderChat < Cases::Ai::BaseService
  MAX_ROUNDS = 4
  HISTORY = 20
  TTL = 7.days

  def self.cache_key(account, user) = "bi_builder:#{account.id}:#{user.id}"

  def self.state(account, user)
    raw = Redis::Alfred.get(cache_key(account, user))
    (raw.present? && JSON.parse(raw)) || { 'messages' => [], 'draft' => nil }
  rescue JSON::ParserError
    { 'messages' => [], 'draft' => nil }
  end

  def self.save(account, user, state) = Redis::Alfred.setex(cache_key(account, user), state.to_json, TTL.to_i)

  def self.reset(account, user) = Redis::Alfred.delete(cache_key(account, user))

  def initialize(ctx)
    super(account: ctx.account)
    @ctx = ctx
    @state = self.class.state(ctx.account, ctx.user)
  end

  attr_reader :state

  def reply(text)
    add('user', text)
    content = run(messages) || ai_unavailable_text('crm_builder.unavailable')
    add('assistant', content)
    self.class.save(@account, @ctx.user, @state)
    @state
  end

  # El Administrador cambia el indicador en prueba a mano (título, meta, colores) desde el panel.
  def update_draft(draft)
    @state['draft'] = draft.presence && normalize(draft)
    self.class.save(@account, @ctx.user, @state)
    @state
  end

  private

  def add(role, content)
    @state['messages'] = (Array(@state['messages']) << { 'role' => role, 'content' => content.to_s, 'at' => Time.current.iso8601 }).last(60)
  end

  def messages
    history = Array(@state['messages']).last(HISTORY).map { |m| { role: m['role'], content: m['content'] } }
    [{ role: 'system', content: system_prompt }, *history]
  end

  def system_prompt
    name = Assistant::Settings.name_for(@account)
    draft = @state['draft'] ? "\nINDICADOR EN PRUEBA (abajo en el panel): #{@state['draft'].to_json}" : ''
    <<~PROMPT
      Eres #{name} · Constructor, en la pestaña Tableros de Kontrolya. Ayudas al dueño (Administrador) a armar su TABLERO DE CONTROL.
      Regla de oro: no preguntes «¿qué gráfica quieres?»; pregunta «¿qué quieres controlar?». La gráfica la escoge Kontrolya sola.
      Para cada cosa que quiera controlar:
      1. Busca la métrica con buscar_metricas (nunca inventes una; solo existen las del catálogo).
      2. Pruébala con probar_indicador: el sistema la calcula con datos reales y te dice el número y el color. Dile el número.
      3. Propón la meta: si es de ventas, la del presupuesto (goal_source budget); si no hay, la sugerida con su historia
         (suggested) o una regla sin meta (vs_previous: avisa si empeora contra el periodo anterior). En listas del «quién»
         (estancadas, sin respuesta, dejaron de comprar) la meta es un tope de cuántos puede haber: verde abajo del tope,
         amarillo al llegar a él, rojo si lo pasa. Pasa siempre `modo` (informativo si no quiere semáforo).
      4. Dile qué pasa en cada color: amarillo le avisa; rojo le propone una tarea al responsable con la lista de a quién
         atender (la aprueba con un toque). Las primeras 2 semanas el indicador está «aprendiendo» (no pinta rojos ni avisa).
      El indicador probado aparece abajo en este panel; él escoge la sección y lo agrega con «Agregar a este tablero»
      (un tablero nuevo es borrador hasta «Guardar tablero»). El acomodo (Lo principal, secciones, tamaños) lo hace él
      arrastrando en el tablero de la derecha. Tú no guardas.
      Si lo que pide no existe, NUNCA te quedes en «no hay»: anótalo con anotar_no_hay y dile cómo empezar a tenerlo:
        B = los datos están en Kontrolya pero falta la métrica (la agregamos); C = vive en su sistema administrativo
        (CONTPAQi, Aspel, Microsip…) y no lo traemos todavía; D = nadie lo captura (un campo, un formulario o importar un Excel).
      Si empieza en blanco, ofrécele una plantilla (ver_plantillas): se escoge en «Tus tableros» › «Nuevo tablero» y se abre como
      borrador; ahí quita o ajusta indicadores y guarda.
      Para cifras sueltas que no van al tablero, que le pregunte a #{name}, el asistente.
      Escribe corto, en español de México, sin tecnicismos ni claves internas, y termina con una sola pregunta.#{draft}
    PROMPT
  end

  def run(messages)
    MAX_ROUNDS.times do
      message = complete(messages)
      return nil unless message

      calls = message['tool_calls']
      return message['content'].to_s.strip.presence if calls.blank?

      messages << message.slice('role', 'content', 'tool_calls')
      calls.each { |call| messages << { role: 'tool', tool_call_id: call['id'], content: tool(call).to_json } }
    end
    nil
  end

  def tool(call)
    args = JSON.parse(call.dig('function', 'arguments').to_s)
    case call.dig('function', 'name')
    when 'buscar_metricas' then search(args['texto'])
    when 'probar_indicador' then try_indicator(args)
    when 'anotar_no_hay' then note_gap(args)
    when 'ver_plantillas' then { plantillas: Bi::Templates.for(@ctx).map { |t| t.slice(:key, :name, :about) } }
    else { error: 'herramienta desconocida' }
    end
  rescue JSON::ParserError
    { error: 'argumentos inválidos' }
  end

  def search(text)
    found = Bi::Catalog.search(text, @ctx, limit: 6)
    found = Bi::Catalog.available(@ctx) if found.empty?
    { metricas: found.map { |m| m.to_h.slice(:key, :name, :about, :unit, :better, :kind, :dims, :goal) } }
  end

  def try_indicator(args)
    draft = normalize(args)
    result = Bi::Query.new(@ctx, draft['spec']).run(series: true)
    metric = Bi::Catalog.find(draft['spec']['metric'])
    evaluation = Bi::Controls::Evaluate.new(draft['control'].to_h, result, metric: metric).call
    @state['draft'] = draft
    { ok: true, valor: result['value'], moneda: result['currency'], meta_del_negocio: result['goal'],
      sugerida: Bi::Controls::SuggestedGoal.from_series(result['series'], metric), color: evaluation[:color], razon: evaluation[:reason],
      contra_anterior_pct: result.dig('compare', 'change_pct') }
  rescue Bi::Query::Denied, Bi::Query::Unknown => e
    { error: e.message }
  end

  def note_gap(args)
    kind = Bi::Catalog.admin_system?("#{args['pregunta']} #{args['falta']}") ? 'C' : args['caso']
    request = BiRequest.note!(account: @account, user: @ctx.user, question: args['pregunta'].to_s, case_kind: kind,
                              missing: args['falta'], source: 'constructor')
    { ok: true, anotada: request.id }
  rescue ActiveRecord::RecordInvalid => e
    { error: e.message }
  end

  # De los argumentos planos de la herramienta (o de la pantalla) al indicador: { title, spec, control }.
  def normalize(args)
    args = args.to_h.stringify_keys
    if args['spec'].is_a?(Hash)
      return args.slice('title', 'spec', 'control', 'companion_spec').merge('spec' => args['spec'].to_h.stringify_keys).compact
    end

    metric = Bi::Catalog.find(args['metric'])
    spec = { 'metric' => args['metric'], 'period' => (Bi::Period.name(args['period']) if metric&.flow?) }.compact
    { 'title' => args['titulo'].presence || metric&.name, 'spec' => spec, 'control' => control_from(args) }
  end

  def control_from(args)
    mode = args['modo'].to_s
    return nil if mode.blank? || mode == 'informativo'

    control = { 'mode' => mode, 'pace' => (true if args['al_ritmo'] == true),
                'actions' => { 'yellow' => args['accion_amarillo'], 'red' => args['accion_rojo'] }.compact.presence }
    control['goal'] = goal_from(args) if mode == 'goal'
    control['drop'] = drop_from(args) if mode.start_with?('vs_')
    control.compact
  end

  def goal_from(args) = { 'source' => args['meta_fuente'].presence || 'fixed', 'value' => args['meta']&.to_f }.compact

  def drop_from(args) = { 'yellow' => (args['empeora_amarillo'] || 10).to_f, 'red' => (args['empeora_rojo'] || 20).to_f }

  def complete(messages)
    return nil if ai_key_missing? || ai_blocked?

    body = { model: AiModels::BUILDER, messages: messages, tools: Bi::BuilderTools::ALL, temperature: 0.2, max_tokens: 900 }
    content = raw_post(body)
    content && JSON.parse(content).dig('choices', 0, 'message')
  end

  def raw_post(body)
    response = http.request(openai_request(body))
    ai_health(response)
    return response.body if response.is_a?(Net::HTTPSuccess)

    Rails.logger.error("[Bi::BuilderChat] OpenAI HTTP #{response.code}: #{response.body.to_s[0, 300]}")
    nil
  rescue StandardError => e
    Rails.logger.error("[Bi::BuilderChat] OpenAI error: #{e.message}")
    nil
  end

  def http
    require 'net/http'
    Net::HTTP.new(URI(API_URL).host, 443).tap do |client|
      client.use_ssl = true
      client.read_timeout = 60
    end
  end

  def openai_request(body)
    Net::HTTP::Post.new(URI(API_URL)).tap do |req|
      req['Authorization'] = "Bearer #{api_key}"
      req['Content-Type'] = 'application/json'
      req.body = body.to_json
    end
  end
end
