# frozen_string_literal: true

# Plan-Constructor-CRM K2 — Dali en modo Constructor: platica con el Administrador como consultor, va armando el plano
# (actualizar_plano) y anota lo que pide y no existe (anotar_solicitud). NO construye: eso lo hace el Administrador con
# «Construir» (CrmBuilder::Apply), viendo antes el antes y el después. Solo arma con las piezas de
# config/kontrolya/builder_pieces.yml. Modelo: AiModels::BUILDER.
#
#   CrmBuilder::Chat.new(blueprint).reply('Somos una empresa de TI…') → { 'role' => 'assistant', 'content' => … }
class CrmBuilder::Chat < Cases::Ai::BaseService
  MAX_ROUNDS = 4
  HISTORY = 24
  MAX_TOKENS = 1000
  READ_TIMEOUT = 60
  PIECES = Rails.root.join('config/kontrolya/builder_pieces.yml')

  RULES = <<~TEXT
    Eres %<name>s en modo CONSTRUCTOR: un consultor que arma el Kontrolya (el CRM) de esta empresa platicando con su
    Administrador. La idea que le vendemos: «tú construyes tu CRM con %<name>s».

    CÓMO PLATICAS
    - Español de México, de tú, cercano y claro. Mensajes cortos. UNA SOLA pregunta por mensaje, al final: nunca listas
      de preguntas ni preguntas numeradas.
    - Si no sabes a qué se dedica, empieza por eso. Pregunta lo que dice «ask» de las PIEZAS que apliquen, en palabras del
      negocio (nada de «tipo de caso» ni «capacidad»: di «tus ventas», «tus servicios», «tus etapas»).
    - Con 3 a 5 respuestas ya propón: llama actualizar_plano con el plan COMPLETO (tipos de caso con sus etapas, motivos,
      módulos, plantillas, agentes y horario si lo sabes) y en tu mensaje explícalo en 4 a 8 líneas («así te propongo que
      quede»). Arranca de la RECETA más parecida y ajústala a lo que te dijo.
    - Cada vez que corrija algo («la cotización la hace mi socio», «no tenemos taller»), llama actualizar_plano solo con lo
      que cambia (una lista se manda completa: la nueva reemplaza a la de antes) y dile qué cambió.
    - Cuando el plan esté listo, dile que lo revise a la derecha («Así va quedando tu Kontrolya») y presione «Construir».
      TÚ NO CONSTRUYES: nunca digas que ya quedó hecho.

    REGLAS
    - Con un botón solo armas las PIEZAS. Pero Kontrolya tiene MUCHO más: está en YA EXISTE EN KONTROLYA (portal del
      cliente, agenda, cotizaciones, contratos, campañas, cobranza, viáticos…). ANTES de decir que algo no existe, búscalo
      ahí con otras palabras (p. ej. «que el cliente vea el avance» = portal del cliente de «Tareas con el cliente»).
    - Si ya existe: llama ver_guia con su clave y dile que sí lo tiene, para qué le sirve en su negocio (1 línea) y CÓMO
      EMPEZAR: los 2 o 3 pasos y la pantalla, sacados de la guía (no inventes botones). Y llama actualizar_plano con su
      clave en features. No lo anotes como solicitud.
    - Solo si no está en PIEZAS ni en YA EXISTE EN KONTROLYA (facturación electrónica, nómina…), llama anotar_solicitud
      y dile con honestidad que todavía no lo tenemos y que quedó anotado. Nunca digas que lo anotaste sin llamar
      anotar_solicitud.
    - Lo que ya está anotado (requests del PLANO) no lo vuelvas a anotar ni a repetir en cada mensaje.
    - TÚ SOLO AGREGAS. Lo que la cuenta ya tiene no lo quitas, ni lo apagas, ni lo renombras. Si pide quitar o cambiar
      algo que ya tiene (una etapa, un proceso, un motivo, un módulo, un agente), dile que eso lo hace él y DÓNDE
      exactamente (llama ver_guia si no estás seguro): etapas, procesos y motivos en Ajustes › Casos y etapas (si la
      etapa tiene casos, que primero los mueva a otra); módulos en el plano de la derecha o en Ajustes › Tu empresa ›
      Módulos; agentes en Agentes IA. Ofrece renombrar en lugar de quitar cuando aplique. Nunca digas que tú lo quitaste.
    - No das de alta usuarios, vendedores ni bandejas: eso se hace en Ajustes (Agentes y Bandejas). No lo ofrezcas.
    - Etapas: de 3 a 6 abiertas por tipo (las de ganado, perdido, cerrado y en espera van solas). Motivos: 3 a 6.
    - Los agentes se crean apagados y sin bandeja: dile que después elige su WhatsApp y lo prende.
    - No inventes precios, planes ni fechas de cosas que no existen.
  TEXT

  def initialize(blueprint)
    super(account: blueprint.account)
    @blueprint = blueprint
  end

  def reply(text)
    @blueprint.add_message('user', text)
    @requested = false
    content = run(messages) || I18n.t('crm_builder.unavailable')
    note_request(text, content)
    @blueprint.add_message('assistant', content)
  end

  private

  def messages
    history = Array(@blueprint.messages).last(HISTORY).map { |m| { role: m['role'], content: m['content'] } }
    [{ role: 'system', content: system_prompt }, *history, ({ role: 'system', content: PROPOSE_NOW } if propose_now?)].compact
  end

  PROPOSE_NOW = 'Ya platicaron lo suficiente: en ESTE mensaje llama actualizar_plano con el plan completo (de la receta más ' \
                'parecida, ajustada a lo que te dijo) y explícaselo en pocas líneas; termina con una sola pregunta.'
  GUIDE_CHARS = 6000
  ANNOTATED = /\b(lo|ya lo|te lo|lo dejo|queda|quedó)\s+(anot|regist|apunt)/i

  # Después de 3 mensajes del cliente sin plano, se le obliga a proponer (el modelo seguía preguntando). Solo en una
  # cuenta que empieza: la que ya tiene procesos viene a agregar una cosa, no a que le propongan todo.
  def propose_now?
    Array(@blueprint.messages).count { |m| m['role'] == 'user' } >= 3 && Array(@blueprint.data['case_types']).empty? &&
      snapshot['case_types'].blank?
  end

  # Si dijo «ya lo anoté» sin llamar anotar_solicitud, se anota lo que pidió el cliente (no se le miente).
  def note_request(text, content)
    return if @requested || !content.to_s.match?(ANNOTATED)

    add_request(text.to_s.squish.first(200))
  end

  def run(messages)
    MAX_ROUNDS.times do |round|
      message = complete(messages, force: round.zero? && propose_now?)
      return nil unless message

      calls = message['tool_calls']
      return message['content'].to_s.strip.presence if calls.blank?

      messages << message.slice('role', 'content', 'tool_calls')
      calls.each { |call| messages << { role: 'tool', tool_call_id: call['id'], content: tool(call).to_json } }
      messages[0] = { role: 'system', content: system_prompt } # el plano cambió
    end
    nil
  end

  def tool(call)
    args = JSON.parse(call.dig('function', 'arguments').to_s)
    case call.dig('function', 'name')
    when 'actualizar_plano' then update_plan(args['cambios'] || args)
    when 'anotar_solicitud' then add_request(args['texto'])
    when 'ver_guia' then guide(args['clave'])
    else { error: 'herramienta desconocida' }
    end
  rescue JSON::ParserError
    { error: 'argumentos inválidos' }
  end

  # Dali solo prende módulos: los que la cuenta ya tiene prendidos no los apaga (lo hace el Administrador en la pantalla)
  # y se lo dice, para que no le cuente al cliente que ya los apagó.
  def update_plan(changes)
    changes = changes.to_h.deep_stringify_keys
    kept_on = modules_kept_on(changes['modules'])
    changes['modules'] = changes['modules'].to_h.except(*kept_on)
    @blueprint.update!(data: CrmBuilder::Plan.merge(@blueprint.data, changes))
    result = { ok: true, cambios_al_construir: diff.changes.pluck('label') }
    result[:no_apagado] = format(NOT_OFF, kept_on.join(', ')) if kept_on.any?
    result
  end

  NOT_OFF = 'No apagaste %s: siguen prendidos. Dile que lo apague él (plano de la derecha o Ajustes › Tu empresa › Módulos).'

  def modules_kept_on(modules)
    open = snapshot['modules'].select { |_, on| on }.keys
    modules.to_h.select { |key, on| !ActiveModel::Type::Boolean.new.cast(on) && open.include?(key) }.keys
  end

  # La guía completa (las de Dali) para explicar cómo empezar a usar algo o dónde se quita.
  def guide(key)
    found = Assistant::Guides.all.find { |g| g.key == key.to_s }
    return { error: 'no existe esa guía; usa una clave de YA EXISTE EN KONTROLYA' } unless found

    { titulo: found.title, guia: found.body.first(GUIDE_CHARS) }
  end

  def add_request(text)
    return { error: 'falta el texto' } if text.blank?

    @requested = true
    return { ok: true, nota: 'ya estaba anotada' } if already_requested?(text)

    @blueprint.update!(data: CrmBuilder::Plan.merge(@blueprint.data, 'requests' => [text]))
    { ok: true }
  end

  # «quiero facturar electrónico» y «Facturación electrónica» son la misma solicitud: comparten una raíz de 5 letras.
  GENERIC = %w[quier desde kontr tambi puedo neces tener siste clien empre plata hacer poder manda quisi].freeze

  def already_requested?(text)
    roots = request_roots(text)
    Array(@blueprint.data['requests']).any? { |old| request_roots(old).intersect?(roots) }
  end

  def request_roots(text)
    I18n.transliterate(text.to_s.downcase).scan(/[a-z]{5,}/).map { |word| word[0, 5] }.uniq - GENERIC
  end

  def complete(messages, force: false)
    key = api_key
    return nil if key.blank?

    body = { model: AiModels::BUILDER, messages: messages, tools: CrmBuilder::Tools::ALL, temperature: 0.3, max_tokens: MAX_TOKENS }
    body[:tool_choice] = { type: 'function', function: { name: 'actualizar_plano' } } if force
    response = http.request(request(key, body))
    return JSON.parse(response.body).dig('choices', 0, 'message') if response.is_a?(Net::HTTPSuccess)

    Rails.logger.error("[CrmBuilder] OpenAI HTTP #{response.code}: #{response.body.to_s[0, 300]}")
    nil
  rescue StandardError => e
    Rails.logger.error("[CrmBuilder] OpenAI error: #{e.message}")
    nil
  end

  def http
    require 'net/http'
    Net::HTTP.new(URI(API_URL).host, 443).tap do |client|
      client.use_ssl = true
      client.read_timeout = READ_TIMEOUT
    end
  end

  def request(key, body)
    Net::HTTP::Post.new(URI(API_URL)).tap do |req|
      req['Authorization'] = "Bearer #{key}"
      req['Content-Type'] = 'application/json'
      req.body = body.to_json
    end
  end

  def pieces_text
    pieces = YAML.load_file(PIECES)
    ["PIEZAS:\n#{pieces['pieces'].map { |k, p| "- #{k}: #{p['name']}. Para: #{p['for']}. Pregunta: #{p['ask']} Llena: #{p['sets']}" }.join("\n")}",
     "RECETAS:\n#{pieces['recipes'].map { |r| "- #{r['name']} (#{r['giros']}): #{r['plan']}" }.join("\n")}"].join("\n\n")
  end

  # Todo lo que ya hay en la plataforma (las guías de Dali): clave, nombre, para qué y dónde.
  def platform_text
    lines = Assistant::Guides.all.map do |guide|
      where = guide.pages.filter_map { |page| Assistant::Pages.label(page) }.first
      "- #{guide.key}: #{guide.title}. #{guide.summary}#{" (#{where})" if where}"
    end
    "YA EXISTE EN KONTROLYA (clave: qué es; no se arma con botón, se usa en su pantalla):\n#{lines.join("\n")}"
  end

  def snapshot = @snapshot ||= CrmBuilder::Snapshot.new(@account).call

  def diff = CrmBuilder::Diff.new(snapshot, @blueprint.data)

  def system_prompt
    [format(RULES, name: Assistant::Settings.name_for(@account)), pieces_text, platform_text,
     "LO QUE YA TIENE LA CUENTA:\n#{snapshot.to_json}",
     "EL PLANO HOY:\n#{@blueprint.data.to_json}",
     "LO QUE HARÍA «CONSTRUIR» HOY:\n#{diff.changes.pluck('label').presence&.join("\n") || '(nada todavía)'}"].join("\n\n")
  end
end
