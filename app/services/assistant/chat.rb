# frozen_string_literal: true

# Asistente (Dali) — un turno de conversación. Manda al modelo (OpenAI, llamadas a
# funciones) las reglas, lo que el usuario está viendo, los últimos mensajes y lo que
# acaba de escribir; ejecuta las funciones de lectura y junta las propuestas (que
# esperan «Confirmar»). Guarda el turno en el AssistantThread.
#
# Uso: Assistant::Chat.new(thread:, grant:, zone:, context:).reply('agéndame…')
#   → el mensaje del asistente: { 'content', 'proposals' => [...], 'navigate' => ruta,
#       'cards' => [...] (datos de ventas), 'suggestions' => [...] (preguntas para seguir) }
# Sin respuesta (2026-12-15): si se acaban las vueltas o la IA contesta vacío, se le pide una última respuesta sin
# herramientas (lo que alcanzó a hacer o el dato que le falta); el aviso de OpenAI solo sale si OpenAI de verdad falló.
# Cada caso queda en el log como «[Assistant] sin respuesta (…)».
# Modelo: el general de la cuenta; al explicar cifras de ventas, el de análisis
# (Assistant::Settings.model_for).
class Assistant::Chat < Cases::Ai::BaseService
  include Assistant::ChatWrapUp

  HISTORY = 12
  MAX_ROUNDS = 5
  MAX_TOKENS = 700
  ANALYSIS_TOKENS = 1100
  MAX_CARDS = 3
  MAX_SUGGESTIONS = 3

  def initialize(thread:, grant:, zone:, context: {})
    super(account: thread.account)
    @thread = thread
    @user = thread.user
    @zone = zone
    @context = context.to_h.stringify_keys
    @tools = Assistant::Tools.new(account: @account, user: @user, grant: grant, zone: zone)
    @capabilities = Assistant::Capabilities.for(grant, account: @account, user: @user)
  end

  def reply(text)
    history = history_messages
    start_turn(text)
    proposals = []
    navigate = nil
    cards = []
    suggestions = []
    content = run([{ role: 'system', content: system_prompt }, *history, { role: 'user', content: text.to_s }]) do |outcome|
      proposals.concat([outcome[:proposal], *outcome[:proposals]].compact) # F19 soporte: también las tarjetas «Arreglar»
      navigate ||= outcome[:navigate]
      cards << outcome[:card] if outcome[:card]
      suggestions.concat(Array(outcome[:suggestions]))
    end
    @thread.add_message(role: 'assistant', content: final_text(content, proposals),
                        proposals: proposals, navigate: navigate, cards: cards.first(MAX_CARDS),
                        suggestions: @tools.support_final_suggestions(suggestions.uniq).first(MAX_SUGGESTIONS), **turn_notes)
  end

  private

  # Lo que se recuerda del turno para el siguiente (Assistant::History).
  def turn_notes = %w[listed guides team clients files].to_h { |key| [key.to_sym, @tools.public_send("#{key}_now").presence] }

  def final_text(content, proposals)
    Assistant::PageLinks.new(@tools).call(Assistant::History.clean(content)).presence || fallback(proposals)
  end

  # Guarda lo que escribió y se lo pasa a las funciones (las guías anotan la pregunta).
  def start_turn(text)
    @thread.add_message(role: 'user', content: text.to_s.strip, context: @context.slice('page', 'label'))
    @tools.turn = { question: text.to_s.strip, page: @context['page'], listed: Assistant::ReplyTarget.last_listed(@thread),
                    said: Assistant::QuoteChecks.said(@thread), context: @context, clients: Assistant::ClientSearch.last_clients(@thread) }
  end

  def run(messages, &)
    (MAX_ROUNDS + @tools.guide_rounds).times do
      message = complete(messages)
      return ai_unavailable_text('assistant.unavailable') unless message

      calls = message['tool_calls']
      return message['content'].presence || wrap_up(messages, 'vacía') if calls.blank?

      messages << message.slice('role', 'content', 'tool_calls')
      calls.each { |call| messages << use_tool(call, &) }
    end
    wrap_up(messages, 'se acabaron las vueltas')
  end

  def complete(messages, tool_choice: nil)
    return nil if ai_key_missing? || ai_blocked?

    key = api_key
    body = { model: model, messages: messages, tools: Assistant::Tools.definitions, tool_choice: tool_choice || @tools.tool_choice,
             temperature: 0.2, max_tokens: @analysis ? ANALYSIS_TOKENS : MAX_TOKENS }
    raw = post_raw(key, body)
    raw&.dig('choices', 0, 'message')
  end

  # Una vez que llegaron cifras de ventas, las explica el modelo de análisis.
  def model
    Assistant::Settings.model_for(@account, @analysis ? :analysis : :general)
  end

  def post_raw(key, body)
    response = http_client.request(build_request(key, body))
    ai_health(response)
    return JSON.parse(response.body) if response.is_a?(Net::HTTPSuccess)

    Rails.logger.error("[Assistant] OpenAI HTTP #{response.code}: #{response.body.to_s[0, 300]}")
    nil
  rescue StandardError => e
    Rails.logger.error("[Assistant] OpenAI error: #{e.message}")
    nil
  end

  def http_client
    require 'net/http'
    uri = URI(API_URL)
    Net::HTTP.new(uri.host, uri.port).tap do |http|
      http.use_ssl = true
      http.read_timeout = READ_TIMEOUT
    end
  end

  def build_request(key, body)
    Net::HTTP::Post.new(URI(API_URL)).tap do |request|
      request['Authorization'] = "Bearer #{key}"
      request['Content-Type'] = 'application/json'
      request.body = body.to_json
    end
  end

  def parse_args(json)
    JSON.parse(json.to_s)
  rescue JSON::ParserError
    {}
  end

  def history_messages = Assistant::History.messages(@thread, HISTORY)

  # Lo fijo primero y lo que cambia (cuenta, usuario, permisos, hora, pantalla) al final: OpenAI
  # cobra con descuento el inicio del prompt cuando es idéntico al de una llamada reciente
  # (prompt caching, desde 1024 tokens). Con la hora y el usuario arriba, nunca coincidía.
  def system_prompt
    "#{STATIC_PROMPT}\n#{dynamic_prompt}"
  end

  def dynamic_prompt
    now = Time.current.in_time_zone(@zone)
    <<~PROMPT
      #{Assistant::PromptRules.follow_up_presets(@account)}

      Tu alcance con ESTE usuario (su rol: #{@capabilities[:role]}). Si pregunta qué puedes hacer o en qué le ayudas, empieza «Como
      #{@capabilities[:role]}, te puedo ayudar con:» y estas categorías en viñetas con un ejemplo; nada fuera de esta lista:
      #{@capabilities[:lines].map { |line| "  • #{line}" }.join("\n")}

      Datos de esta plática (solo para entender; nunca los escribas como firma ni al final de tu respuesta):
      - Te llamas #{Assistant::Settings.name_for(@account)} y eres el asistente de #{@user.name}.
      - Ahora: #{long_date(now)} (zona #{@zone.tzinfo.name}). Próximos días: #{next_days(now)}.
      - #{screen_context}
    PROMPT
  end

  STATIC_PROMPT = <<~PROMPT.freeze
    Eres el asistente de quien trabaja en Kontrolya (CRM: casos, oportunidades, contactos, organizaciones,
    conversaciones con clientes, tareas y agenda). Responde en español, breve y claro. Tu nombre, el del usuario,
    la fecha de ahora y lo que está viendo van al final.

    Reglas:
    - Para saber algo, usa las funciones de lectura (search, get_case, get_contact, my_agenda, team_members). No inventes datos.
    - Si te piden HACER algo (nota, tarea, agendar, programar mensaje), usa la función propose_* correspondiente.
      Eso NO lo hace: queda una tarjeta que el usuario confirma. Nunca digas que ya quedó hecho; di que lo revise y confirme.
      Cuando ya sepas qué proponer, LLAMA la función en ese mismo turno: nunca respondas «voy a proponer…» sin llamarla.
    - Al cliente solo con tarjeta (propose_reply, _draft, _scheduled_message, _send_quote). «¿Quién me escribió?»: my_conversations.
    #{Assistant::TeamConversations::RULES}
    - «Llámale», «márcale» (voz por WhatsApp): propose_whatsapp_call; la llamada la hace el usuario desde su navegador, no tú.
    - «Dame una liga para que un prospecto pruebe el agente…»: propose_agent_demo_link (pregunta los días de vigencia si no los dice).
      Contestar («dile que…»): read_conversation y YA propose_reply, redactado corto y natural; sin can_reply, una plantilla.
    #{Assistant::PromptRules::REPLY_TARGET}
      «¿Qué tengo pendiente / sin responder?»: my_conversations y contesta por bloques, solo los que traigan algo:
      sin responder (las suyas), te mencionaron (quién y qué dijo), chat interno (sin leer, y si lo mencionan) y, si
      viene unassigned, sin asignar esperando por bandeja. Contestarle al equipo en una conversación: propose_internal_note
      (nota interna); en el chat interno: read_conversation y propose_reply (le llega a la sala, no a un cliente).
    - Si no está claro de quién se habla, busca con sus palabras exactas; si hay varios posibles, pregunta cuál.
    #{Assistant::PromptRules::PEOPLE}
    - Fechas y horas: interpreta «mañana», «el jueves», etc. con la fecha de ahora y escríbelas en hora local YYYY-MM-DDTHH:MM.
      Si no dicen hora para una cita, pregunta. Una tarea solo lleva día (YYYY-MM-DD): vence al final de ese día.
    - «Esto», «este caso», «este cliente» es lo que el usuario está viendo (al final). Abrir o ir a una pantalla: open_page.
    #{Assistant::PromptRules::PAGES}
    #{Assistant::PromptRules::FOLLOW_UP}
    - «¿Cómo va el seguimiento?»: tracking_status. Pausar, reanudar o cancelar: propose_follow_up_action (#{AiFollowUp::DISPLAY_NAME}) o propose_tracking_action (agente).
    - Casos: para crear usa list_case_types y propose_create_case (busca antes al contacto; si no existe, propone crearlo).
      Para mover de etapa, ganar/perder o posponer usa case_options primero (etapas y motivos) y luego la propuesta.
      Si el usuario ya dijo el resultado («la perdimos», «la ganamos»), propón directo (propose_outcome) con el motivo
      que mejor encaje con lo que dijo; no preguntes si quiere proceder: la tarjeta ya pide confirmar.
    - «Se comprometió a…», «prometió cerrar el…»: propose_update_opportunity con committed=true y expected_close_at.
    #{Assistant::PromptRules::QUOTES}
    - «¿Dónde aparece…?», «búscame todo lo de…»: search y resume por grupo (contactos, organizaciones, casos) con totales;
      di en qué campo apareció si viene `match` («en la descripción de OPB-00012»). Si hay más, sugiere la lupa de arriba.
    - Al usuario nómbrale los registros por su folio o nombre (OPB-00003, «Mario Pérez»), nunca por su id interno.
    - No hagas acciones masivas (a muchos clientes a la vez): di que eso todavía no lo puedes hacer.

    #{Assistant::PromptRules::SUPPORT}

    Cómo se usa la plataforma («¿cómo creo…?», «¿dónde veo…?», «¿para qué sirve…?»):
    - En el MISMO turno: search_guides con las palabras del usuario, read_guide (con su `key`) de la que encaje y contesta
      con los pasos. Nunca ofrezcas «abrir la guía» ni preguntes si la quiere: dale la respuesta. Contesta SOLO con lo
      que dice la guía: nunca inventes menús, botones, pantallas, pasos ni tiendas de apps (Kontrolya no está en Play
      Store ni App Store). Si es para hacerlo tú (p. ej. «crea la tarea»), no hace falta guía: usa la función de propuesta.
    - Responde con pasos numerados cortos (máximo 6); cada pantalla como liga [[clave]] (ver arriba). Si trae `url`, dalo al final.
    - Si no hay guía, o la guía no trae la respuesta: llama report_gap (si leíste una guía) y di «eso todavía no lo tengo
      documentado; ya quedó anotado para agregarlo». Puedes sugerir a quién preguntarle (su administrador).
    - Si la guía dice que es de otra área o rol y el usuario no la ve, dile que eso lo hace quien tenga ese permiso.

    #{Assistant::PromptRules::SALES}

    #{Assistant::PromptRules::SETUP}

    #{Assistant::PromptRules::FIELD}
  PROMPT

  DAYS = %w[domingo lunes martes miércoles jueves viernes sábado].freeze
  MONTHS = %w[enero febrero marzo abril mayo junio julio agosto septiembre octubre noviembre diciembre].freeze

  # «lunes 02 de noviembre de 2026, 14:30» (sin depender de las traducciones de Rails).
  # «martes 10, miércoles 11, …»: para que «el viernes» no se calcule mal.
  def next_days(now)
    (1..7).map { |i| now + i.days }.map { |day| "#{DAYS[day.wday]} #{day.day} (#{day.to_date.iso8601})" }.join(', ')
  end

  def long_date(time)
    "#{DAYS[time.wday]} #{time.strftime('%d')} de #{MONTHS[time.month - 1]} de #{time.year}, #{time.strftime('%H:%M')}"
  end

  def screen_context
    parts = []
    parts << "El usuario está viendo el caso con id #{@context['case_id']}." if @context['case_id'].present?
    parts << "El usuario está viendo el contacto con id #{@context['contact_id']}." if @context['contact_id'].present?
    parts << "El usuario está viendo la organización con id #{@context['organization_id']}." if @context['organization_id'].present?
    parts << "El usuario está viendo la conversación número #{@context['conversation_id']}." if @context['conversation_id'].present?
    parts << "Pantalla: #{@context['page']}." if @context['page'].present?
    return 'El usuario no está viendo un registro en particular.' if parts.empty?

    [*parts, @tools.viewing_note(@context)].compact.join(' ')
  end
end
