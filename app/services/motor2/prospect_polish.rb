# frozen_string_literal: true

# Motor 2.0 › «Atención a prospectos» — lo que el código asegura en cómo escribe (Motor2::Functions::ProspectWording,
# 2026-12-24). Los demás agentes no pasan por aquí. Lo incluye Motor2::ReplyPolish; Motor2::QuestionGuard lo corre al final:
#   - a una pregunta de datos no le contesta con «¡Claro que sí!»;
#   - sin preguntas que no se entienden solas («¿Quieres?») ni una pregunta más a quien solo agradeció;
#   - no ofrece fotos de unidades que no tienen;
#   - si contestó con una respuesta de la empresa que lleva liga (mapa, catálogo), la liga va.
module Motor2::ProspectPolish
  OPENING = /\A\s*¡?\s*(claro(\s+que\s+s[ií])?|con\s+(mucho\s+)?gusto|por\s+supuesto|(muy\s+)?buena\s+pregunta)\s*[!.,]+\s*/i
  ASKS_DATA = /(^|[¿\s])(d[oó]nde|cu[aá]nt[oa]s?|cu[aá]ndo|cu[aá]l(es)?|qué|
               a\s+qu[eé]\s+hora|horarios?|ubicaci[oó]n|direcci[oó]n)(\b|\?)/xi
  REQUEST = /\b(me\s+(puedes|podr[ií]as|pasas|das|mandas|env[ií]as|ayudas)|p[aá]same|m[aá]ndame|env[ií]ame|quiero|quisiera)\b/i
  VAGUE = /\s*¿\s*(y\s+)?(quieres?|gustas?|te\s+gustar[ií]a|le\s+gustar[ií]a|(te|le)\s+(parece|late|interesa)|te\s+animas|s[ií]|va)\s*\?/i
  PHOTO_OFFER = /\s+(o|y|u)\s+fotos\b|\bfotos\s+(o|y)\s+/i
  PHOTO_QUESTION = /[ \t]*¿[^¿?]*\bfotos?\b[^¿?]*\?/i
  BEFORE_LINK = 12 # las palabras antes de la liga dicen de qué es («Tuxpan No. 30, Zapopan: https://…»)
  SAME_TOPIC = 0.5

  private

  def prospect_wording(text)
    return text unless @mode == :reply && text.present? && @config&.function.is_a?(Motor2::Functions::Prospects)

    STEPS.reduce(text) { |current, step| send(step, current).presence || current }
  end

  STEPS = %i[with_exact_canned without_empty_opening without_vague_question without_photo_offer without_push with_company_link].freeze

  # «Enviar tal cual»: contestó con una respuesta de la empresa y la redactó de nuevo: va la suya, completa. Si toca una
  # pregunta de la empresa, esa cierra el mensaje.
  def with_exact_canned(text)
    return text unless @config.function.exact_canned? && @decision.nil?

    content = canned_said(topic_words(without_last_question(text)).uniq)
    return text unless content

    ask = pending_question
    ask ? [without_last_question(content), ask].join("\n\n") : content.strip
  end

  # La predefinida (sin instrucciones internas) de la que salió lo que escribió, o nil.
  def canned_said(words)
    contents = canned_rows.reject { |row| row['instrucciones_internas'] }.pluck('informacion').compact
    best = contents.max_by { |info| (words & topic_words(info)).size }
    best if best && words.any? && (words & topic_words(best)).size >= words.size * SAME_TOPIC
  end

  def without_empty_opening(text)
    said = @last_customer.to_s
    return text unless said.match?(ASKS_DATA) && !said.match?(REQUEST) && !@config.function.exact_canned?

    text.sub(OPENING, '').sub(/\A([¿¡]?)(\p{Ll})/) { "#{Regexp.last_match(1)}#{Regexp.last_match(2).upcase}" }
  end

  def without_vague_question(text) = text.gsub(VAGUE, '').strip

  # Con inventario: solo si alguna de las que le ofreció tiene foto.
  def without_photo_offer(text)
    offered = Array(@state['unidades']).pluck('id')
    return text if offered.empty? || !text.match?(PHOTO_QUESTION) || InventoryUnit.where(id: offered).any? { |u| u.photos.attached? }

    text.gsub(PHOTO_QUESTION) do |question|
      kept = question.sub(PHOTO_OFFER, '')
      kept.match?(/\bfotos?\b/i) ? '' : kept
    end.strip
  end

  # «Gracias» y nada pendiente: no se le insiste con otra pregunta.
  def without_push(text)
    return text unless farewell? && pending_question.blank?

    text.sub(/[^.!?\n]*¿[^¿?]*\?[\s\p{Emoji_Presentation}]*\z/, '').strip
  end

  def with_company_link(text)
    return text if text.match?(KnowledgeBase::LinkGuard::URL_RE)

    url, about = company_links.find { |_url, words| same_topic?(text, words) }
    return text unless url

    @trace.event(:revision, "le faltaba la liga de la respuesta de la empresa: #{url}")
    lines = text.split("\n")
    at = lines.each_index.max_by { |i| (about & topic_words(lines[i])).size }
    lines.insert(at + 1, url).join("\n")
  end

  # [[liga, palabras que la anteceden]] de las predefinidas que encontró en este turno.
  def company_links = canned_rows.reject { |row| price_only?(row) || other_option?(row) }.flat_map { |row| links_of(row['informacion'].to_s) }

  # Con precio y ofertas por pasos, la liga de la ficha no se agrega sola al dar el precio: va con la oferta o si la pide.
  WANTS_LINK = /\b(ligas?|links?|enlaces?|inscrib\w*|inscripci[oó]n|registr\w*|comprar|apartar|pagar)\b/i

  def price_only?(row) = find_skill('offer_steps')&.sheet?(row['codigo']) && !@last_customer.to_s.match?(WANTS_LINK)

  # Con ofertas por pasos se sabe de cuál opción se habla: la liga de otra no va.
  def other_option?(row) = find_skill('offer_steps')&.other_option?(row['codigo'])

  def canned_rows
    Array(@evidence).grep(/\ARespuestas predefinidas: \[/).flat_map do |found|
      JSON.parse(found.delete_prefix('Respuestas predefinidas: '))
    rescue JSON::ParserError
      []
    end
  end

  def links_of(content)
    content.to_enum(:scan, KnowledgeBase::LinkGuard::URL_RE).map do
      match = Regexp.last_match
      [match[0].sub(/[.,;)]+\z/, ''), topic_words(match.pre_match).last(BEFORE_LINK)]
    end
  end

  def same_topic?(text, about) = about.size >= 3 && (about & topic_words(text)).size >= about.size * SAME_TOPIC

  def topic_words(text) = UnitSales::AgentSearch.plain(text).scan(/[a-z0-9]+/).select { |w| w.size >= 4 || w.match?(/\d/) }

  # Preguntó algo en el mismo mensaje en que se pasó (dio sus datos y «¿dónde están?») y no se buscó: el pase no se come la
  # respuesta.
  ANSWER_TOO = 'Ya quedó pasado con el equipo (no vuelvas a llamar esa herramienta), pero el cliente también preguntó algo y ' \
               'contestaste sin buscarlo: búscalo con buscar_en_fuentes y reescribe tu mensaje con esa respuesta primero.'

  def ensure_answered(messages, text)
    return text unless passed_without_searching?

    @trace.event(:revision, 'al pasarlo contestó sin buscar')
    messages << { role: 'assistant', content: text } << { role: 'system', content: ANSWER_TOO }
    again = clean(run(messages))
    again.present? && !unsourced?(again) ? again : text
  end

  def prospects_passed?
    @mode == :reply && %w[handoff qualified].include?(@decision&.first) && @config.function.is_a?(Motor2::Functions::Prospects)
  end

  def passed_without_searching?
    prospects_passed? &&
      Motor2::Skills::QualifyFlow.asking_info?(@last_customer) && canned_rows.empty? && can_search_unused? &&
      Motor2::AnswerCheck.new(account: @account).about_business?(message: @last_customer, business: business_text)
  end
end
