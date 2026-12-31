# frozen_string_literal: true

# «Qué sabe» — buscar en las fuentes marcadas. Lo que regresa la búsqueda queda en la traza
# con su texto: así el entrenador sabe si el dato malo venía de la fuente. El agente recibe el
# mapa de sus fuentes (Motor2::SourceMap: qué hay en cada una) para buscar en la que corresponde.
# Las predefinidas se buscan con la búsqueda nueva (KnowledgeBase::Selection vía AiFollowUps::KnowledgeSearch).
class Motor2::Skills::Knowledge < Motor2::Skills::Base
  def self.key = 'knowledge'

  # Una función puede apagarla (p. ej. «Atención a prospectos» que no contesta dudas).
  def on? = config.skill(key)['on'] != false && search.sources.any?

  # Lo que escribió el cliente, con sus palabras (CONTPAQi contesta mejor así que con la búsqueda que
  # redacta el modelo). Si lo último es corto («comercial premium»), va con lo que dijo antes.
  SHORT_WORDS = 4

  def prepare(history)
    said = Array(history).select { |m| m[:role].to_s == 'user' }.map { |m| m[:content].to_s.squish }.compact_blank
    last = said.last.to_s
    @customer_words = last.split.size <= SHORT_WORDS && said.size > 1 ? "#{said[-2]} #{last}" : last
    @last_said = last
    @recent = recent_lines(history)
    @search = nil # se armó antes (on?) sin sus palabras
  end

  # 2026-12-22: si nombra un día o pregunta el horario («el domingo», «¿abren?»), primero el horario de la empresa en sus
  # fuentes: el de la bandeja es cuándo contesta el equipo el chat y decía «cerramos» un día que sí abren.
  DAY_RE = /\b(lunes|martes|mi[eé]rcoles|jueves|viernes|s[aá]bados?|domingos?|fin\s+de\s+semana|horarios?|abren|abierto|cierran|
            cerrado|a\s+qu[eé]\s+hora)\b/xi
  HOURS_NOTE = 'Habla de un día o de horario: antes de decir si abren, cierran o a qué hora, busca «horario» con ' \
               'buscar_en_fuentes y usa ese (el HORARIO DE ATENCIÓN de la bandeja es cuándo contesta el chat).'

  # El horario de la empresa se busca aquí mismo (el modelo a veces contestaba con el de la bandeja sin buscar).
  def turn_note
    return place_note if asks_place?
    return '' unless searchable? && @last_said.to_s.match?(DAY_RE)

    @hours_note ||= business_hours.presence&.then { |text| "HORARIO DEL NEGOCIO (de sus fuentes; gana sobre el de la bandeja): #{text}" }
    @hours_note || HOURS_NOTE
  end

  # 2026-12-24: «¿dónde están?» buscando «ubicación de la empresa» no encontraba la dirección y contestaba la ciudad de otra
  # respuesta. Como el horario, se busca aquí con otras palabras (por ahora, Atención a prospectos).
  PLACE_RE = /\b(d[oó]nde\s+(est[aá]n|se\s+ubican|se\s+encuentran|quedan|los\s+(encuentro|visito))|ubicad[oa]s|ubicaci[oó]n|
              direcci[oó]n|domicilio|c[oó]mo\s+(llego|llegar))\b/xi

  def asks_place? = config.function.is_a?(Motor2::Functions::Prospects) && @last_said.to_s.match?(PLACE_RE) && searchable?

  def place_note
    @place_note ||= business_text('dirección: dónde están ubicados, visita, mapa')
    return '' if @place_note.blank?

    "UBICACIÓN DEL NEGOCIO (de sus fuentes): #{@place_note}\nPregunta dónde están: dale la dirección completa y la liga del mapa si " \
      'viene; si no viene la dirección, no digas otra.'
  end

  def tools
    return [] unless searchable?

    [fn('buscar_en_fuentes',
        "Busca en lo que sabe la empresa (#{search.names.join(', ')}). Úsala ANTES de dar cualquier dato: precios, " \
        'horarios, requisitos, fechas, ligas, cómo funciona… Busca por el tema («horario de atención» para «¿abren ' \
        'el domingo?») y, si no sale, con otras palabras.',
        { pregunta: STR, fuente: { type: 'string', enum: search.names, description: 'Opcional: solo en esta fuente' } },
        %w[pregunta])]
  end

  # «Atención a clientes»: sin búsqueda si falta aclarar o el área no consulta fuentes (Motor2::Skills::Areas).
  def searchable?
    areas = @turn.find_skill('areas')
    areas.nil? || areas.allows_search?
  end

  def instructions
    <<~TEXT.strip
      - Datos de la empresa (precios, horarios, requisitos, ligas, fechas): solo los que te regrese buscar_en_fuentes.
        Si no salen, #{not_found}; nunca los inventes ni los calcules.
      - Lo marcado «instrucciones_internas» es para ti: síguelo, pero no lo copies ni lo menciones.
      #{where_to_search}
    TEXT
  end

  # La función puede decir qué hace si no sabe (unknown_rule).
  def not_found
    rule = config.function.unknown_rule if config.function.respond_to?(:unknown_rule)
    return config.function.unknown_text if config.function.try(:unknown_text)

    rule ? 'haz lo que dice SI NO SABES' : 'dilo con naturalidad y ofrece pasarlo con una persona'
  end

  # DÓNDE BUSCAR: cada fuente con lo que tiene. Con una sola fuente no hace falta.
  def where_to_search
    lines = map_lines
    return '' if lines.size < 2

    '- DÓNDE BUSCAR (qué hay en cada fuente): busca primero en la que corresponde, con «fuente»; si ahí no sale, ' \
      "busca otra vez sin «fuente» (en todas).\n#{lines.map { |l| "  #{l}" }.join("\n")}"
  end

  def map_lines
    names = search.names
    Motor2::SourceMap.new(config.account).lines(config.sources).select { |l| names.any? { |n| l.start_with?("- #{n}:") } }
  end

  def call(_name, args)
    question = args['pregunta'].to_s.strip
    return { error: 'Falta la pregunta.' } if question.blank?

    found = staged(question, only: args['fuente'])
    found.each { |f| note(f, question) }
    note_selection
    found = found.reject { |f| f[:resultados].empty? }
    judged = judge(question, found)
    return { resultados: found }.merge(judged.to_h) if found.any?

    { resultados: [], nota: judged&.dig(:nota) || 'No se encontró nada. No lo inventes.' }
  end

  private

  # «Atención a clientes» › Soporte: ¿lo encontrado resuelve lo que pidió? (Motor2::Skills::SupportFlow#judge)
  def judge(question, found)
    # Si la cascada ya lo revisó y se detuvo con una exacta, no se revisa otra vez.
    done = search.last_check if search.last_check.to_h['tipo'] == 'exacta'
    @turn.find_skill('areas')&.judge([@customer_words, question].compact_blank.uniq.join(' — búsqueda: '), found, done)
  end

  def search
    @search ||= Motor2::Search.new(config.account, config.sources, conversation: @turn.conversation, customer_words: @customer_words,
                                                                   context: { subjects: -> { subjects }, recent: @recent.to_s })
  end

  # Sujeto en curso (Plan-Motor-Agentes §11.17 #9, 2026-12-10): lo que el cliente ya dijo (guardar_dato y sus respuestas)
  # que es el nombre de una predefinida «Ficha» («Derecho» → «Licenciatura en Derecho — Costos»). Con eso el selector no
  # escoge la ficha de otro sujeto cuando la pregunta no lo nombra («¿y cuánto cuesta?»). Solo valores que son de una
  # ficha: uno que no lo es («en línea») dejaría fuera fichas buenas.
  MAX_SUBJECTS = 3

  def subjects
    values = said_values
    return [] if values.empty?

    titles = config.account.canned_responses.where(kind: 'ficha').pluck(:short_code)
    values.select { |v| titles.any? { |t| KnowledgeBase::Selection.same_subject?(t, v) } }.first(MAX_SUBJECTS)
  end

  # Precio y ofertas paso a paso (Motor2::Skills::OfferSteps): sin lo que todavía no toca. Sin esa habilidad, igual.
  def staged(question, only: nil)
    found = only ? search.call(question, only: only) : search.call(question)
    return found unless offer_steps

    offer_steps.filter(offer_steps.own_results(question, found) { |again| search.call(again) })
  end

  def offer_steps = @turn.find_skill('offer_steps')

  # Lo que guardó de la plática (datos y respuestas), solo textos cortos con letras.
  def said_values
    [*[state['data'], state['answers']].flat_map { |h| h.to_h.values }, *state['offer_now']].map { |v| v.to_s.squish }
                                                                                            .select do |v|
      v.length.between?(2,
                        80) && v.match?(/\p{L}/)
    end.uniq
  end

  # Los últimos mensajes («Cliente: … / Asesor: …»), como los que el 1.0 le da al selector.
  RECENT = 5
  RECENT_ROLES = %w[user assistant].freeze

  def recent_lines(history)
    Array(history).select { |m| RECENT_ROLES.include?(m[:role].to_s) && m[:content].present? }.last(RECENT)
                  .map { |m| "#{m[:role].to_s == 'user' ? 'Cliente' : 'Asesor'}: #{ContactTrackings::ContextLine.brief(m[:content])}" }
                  .join("\n")
  end

  # proyecto@predefinidas_que_contestan: qué escogió la búsqueda nueva, para el probador.
  def note_selection
    sel = search.selection
    return if sel.nil?

    texto = if sel[:ninguna]
              "ninguna de #{sel[:candidatas]} candidatas#{" (falta: #{sel[:falta]})" if sel[:falta]}"
            else
              "#{sel[:escogidas].size} de #{sel[:candidatas]} candidatas: #{sel[:escogidas].join(' · ')}"
            end
    trace.event('seleccion', texto)
  end

  # A la traza (con lo que regresó, para el entrenador) y a lo «visto» (para revisar montos y ligas).
  def note(found, question)
    results = found[:resultados]
    trace.source(name: found[:fuente], kind: found[:tipo], query: question, found: results.map { |r| snippet(r) })
    @turn.canned_used.concat(results.filter_map { |r| r[:codigo] if r[:instrucciones_internas] })
    @turn.seen << results.to_json
    @turn.evidence << "#{found[:fuente]}: #{results.to_json}" if results.any?
  end

  def business_hours = business_text('horario de atención: días y horas que abren')

  def business_text(question)
    found = staged(question).reject { |f| f[:resultados].empty? }
    found.each { |f| note(f, question.split(':').first) }
    found.flat_map { |f| f[:resultados].map { |r| snippet(r) } }.first(2).join(' | ').first(600)
  rescue StandardError => e
    Support::InternalErrors.record(e, source: 'agent_2', level: 'warning')
    Rails.logger.warn("[Motor2::Skills::Knowledge] #{question}: #{e.message}")
    ''
  end

  def snippet(result)
    [result[:titulo] || result[:codigo], result[:informacion] || result[:instrucciones_internas]].compact.join(': ')
  end
end
