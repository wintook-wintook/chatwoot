# frozen_string_literal: true

# Plan-Constructor-CRM K2 — Dali en modo Constructor: platica con el Administrador como consultor, va armando el plano
# (actualizar_plano) y anota lo que pide y no existe (anotar_solicitud). NO construye: eso lo hace el Administrador con
# «Construir» (CrmBuilder::Apply), viendo antes el antes y el después. Solo arma con las piezas de
# config/kontrolya/builder_pieces.yml. Modelo: AiModels::BUILDER.
#
#   CrmBuilder::Chat.new(blueprint).reply('Somos una empresa de TI…') → { 'role' => 'assistant', 'content' => … }
class CrmBuilder::Chat < Cases::Ai::BaseService
  include CrmBuilder::Prompt

  MAX_ROUNDS = 4
  HISTORY = 24
  MAX_TOKENS = 1000
  READ_TIMEOUT = 60

  def initialize(blueprint)
    super(account: blueprint.account)
    @blueprint = blueprint
  end

  def reply(text)
    @blueprint.add_message('user', text)
    @requested = false
    @handoff = nil
    content = run(messages) || ai_unavailable_text('crm_builder.unavailable')
    note_request(text, content)
    turn_on_workshop(text)
    @blueprint.add_message('assistant', content, 'ask' => @handoff)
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

  ASKED_WORKSHOP = /\b(prend|activ|enciend|encend)\w*\s+(el\s+|mi\s+)?(m[óo]dulo\s+)?(de\s+)?taller\b/i

  # Si pidió prender el taller y Dali lo explicó sin pasarlo al plano, se pone (2026-12-17): que no diga que al construir
  # se prende algo que no está. Sin efecto si ya está en el plano, si lo preguntó («¿cómo prendo…?») o si dijo que no.
  def turn_on_workshop(text)
    return if @handoff || !text.to_s.match?(ASKED_WORKSHOP) || text.to_s.match?(/\b(no|c[óo]mo)\b/i)

    data = @blueprint.data
    asked = snapshot.dig('modules', 'workshop') ? { 'workshop_setup' => true } : { 'modules' => { 'workshop' => true } }
    asked['modules_off'] = Array(data['modules_off']) - ['workshop']
    @blueprint.update!(data: CrmBuilder::Plan.merge(data, asked))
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
    when 'pasar_a_asistente' then hand_off(args['pregunta'])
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

  # Lo que no es de construir (cifras, cómo registrar algo, sus clientes…) lo contesta Dali, el asistente: la pantalla
  # le abre su panel con la pregunta ya escrita.
  def hand_off(question)
    return { error: 'falta la pregunta' } if question.blank?

    @handoff = question.to_s.squish.first(500)
    { ok: true, nota: 'La pantalla abre a Dali, el asistente, con la pregunta. Tú solo di en una línea que ahí se la contesta.' }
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

  def already_requested?(text) = Array(@blueprint.data['requests']).any? { |old| CrmBuilder::Requests.same?(old, text) }

  def complete(messages, force: false)
    return nil if ai_key_missing? || ai_blocked?

    key = api_key
    body = { model: AiModels::BUILDER, messages: messages, tools: CrmBuilder::Tools::ALL, temperature: 0.3, max_tokens: MAX_TOKENS }
    body[:tool_choice] = { type: 'function', function: { name: 'actualizar_plano' } } if force
    response = http.request(request(key, body))
    ai_health(response)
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

  def snapshot = @snapshot ||= CrmBuilder::Snapshot.new(@account).call

  def diff = CrmBuilder::Diff.new(snapshot, @blueprint.data)
end
