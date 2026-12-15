# frozen_string_literal: true

# Campañas con IA — que conteste lo que sí sabe y no invente lo que no (pruebas de plática larga con IA real, 2026-12-14:
# decía «no tengo ese dato» de un teléfono que estaba en la información, no buscaba la dirección en las predefinidas, dijo que
# abrían un sábado y que un estacionamiento era techado). Lo que sabe = su ficha + lo que salga en sus fuentes:
#   ensure_known    si preguntó algo: busca en sus fuentes (si la IA no lo hizo), revisa que lo que afirma esté ahí
#                   (Motor2::EvidenceCheck) y que conteste lo que preguntó; si no, lo reescribe o lo da por no sabido
#   knows_answer?   antes de pasarlo por «no sé»: ¿de verdad no está? (Motor2::AnswerCheck#known?); también lo usa
#                   Motor2::Skills::Handoff
module Motor2::CommunicateKnown
  ALSO = "Esto salió en las respuestas predefinidas para lo que preguntó:\n%<found>s\nSi contesta justo lo que preguntó, reescribe tu " \
         'mensaje con eso. Si tu mensaje ya lo contesta bien, repítelo igual. No agregues lo que no preguntó.'
  KNOWN_NOW = "Sí lo sabes, está aquí:\n%<info>s\nContéstale justo lo que preguntó con eso, o haz lo que dice para ese caso (dar un " \
              'teléfono, pedirle un dato…). No digas que no lo tienes ni lo pases por eso.'
  UNKNOWN_SILENT = 'No tengo ese dato.'

  def knows_answer?
    return @knows_answer if defined?(@knows_answer)

    look_up
    @knows_answer = Motor2::AnswerCheck.new(account: @account).known?(information: known_text, message: @last_customer)
  end

  def known_now = format(KNOWN_NOW, info: known_text.first(4000))

  # Preguntó algo de la empresa (ni otro tema ni pedir una persona). Las campañas de antes, sin «si no sabe algo», no.
  def campaign_question?
    @mode == :reply && campaign? && @config.function.not_found.present? && !@config.function.survey? &&
      Motor2::Skills::QualifyFlow.asking_info?(@last_customer) && !other_topic?
  end

  # Motor2::Skills::Handoff, antes de pasarlo: lo que sabe o lo que la empresa pidió hacer en ese caso.
  def handoff_hint
    return nil if answering_us?

    campaign_question? && knows_answer? ? known_now : @config.function.before_handoff
  end

  # «Es el 4471»: contestó el dato que LA IA le pidió antes de pasarlo; ya no hay nada más que revisar. La pregunta de la
  # plantilla («¿pudiste ver lo que te mandamos?») no pide un dato: un «gracias» a ella no es una respuesta.
  ASKED_FOR = /\b(n[uú]mero|folio|dato|nombre|correo|tel[eé]fono)\b[^.!?\n]*(\?|por\s+favor|[.!])|
               \b(necesito\s+que\s+me|me\s+(puedes\s+|podr[ií]as\s+)?(das|dar|des|pasas|pasar|pases|compart\w+|proporcion\w+))\b/xi

  def answering_us?
    said = Array(@said_before)
    said.size > 1 && said.last.to_s.match?(ASKED_FOR) && !farewell? && !Motor2::Skills::QualifyFlow.asking?(@last_customer)
  end

  private

  def ensure_known(messages, text)
    return text if @decision || @attachments.any? || answered_by_tool? || !campaign_question?

    text = rewrite_with(messages, text, format(ALSO, found: @evidence.join("\n").first(4000))) if look_up
    settled?(text) ? text : say_known(messages, text)
  end

  # Le mandó la liga, la información o una cotización, o vio horarios: esa es la respuesta.
  NOT_AN_ANSWER = %w[buscar_en_fuentes actualizar_contacto pasar_a_humano].freeze

  def answered_by_tool? = @trace.tools.any? { |t| t['ok'] && NOT_AN_ANSWER.exclude?(t['name']) }

  HAND_OVER = /\bp[aá]s(ar|a|en|e)(lo|la|los|las)?\b|\bcomun[ií](car|ca|que)/i
  NOW_PASS = 'Ya te dio el dato que le pediste. Si LA FICHA dice que con ese dato lo pases a una persona, llama YA pasar_a_humano; si ' \
             'no, repite tu mensaje igual.'

  # «Si preguntan por un pedido, pide el número antes de pasarlo»: ya lo dio y la IA le volvía a contar el aviso.
  def ensure_promised_pass(messages, text)
    return text unless @decision.nil? && @mode == :reply && @config.function.try(:communicate?) && answering_us?
    return text unless @config.function.facts['notice'].to_s.match?(HAND_OVER)

    rewrite_with(messages, text, NOW_PASS)
  end

  # Ya decidió, dice que no sabe (eso lo ve ensure_communicate), o contesta lo que preguntó con lo que sabe.
  def settled?(text)
    @decision.present? || text.match?(Motor2::CommunicateChecks::UNKNOWN_SAID) || (confirmed?(text) && grounded?(text) && to_the_point?(text))
  end

  # «No incluye comida»: negar también es afirmar; solo si lo que sabe de verdad lo dice.
  DENIES = /\bno\s+(?:se\s+)?(?:incluye|incluimos|hay|contamos|ofrecemos|damos|dan|manejamos|aceptamos|permit)/i

  def grounded?(text) = !text.match?(DENIES) || knows_answer?

  def to_the_point?(text) = Motor2::AnswerCheck.new(account: @account).replies?(question: @last_customer, reply: text)

  # Con lo que sabe, otra vez; si tampoco así contesta lo que preguntó, se dice que no se tiene.
  def say_known(messages, text)
    return UNKNOWN_SILENT unless knows_answer?

    again = rewrite_with(messages, text, known_now)
    @decision.present? || to_the_point?(again) ? again : UNKNOWN_SILENT
  end

  # Busca su pregunta en las predefinidas si la IA no buscó (o buscó con otras palabras y no salió nada). true si salió algo nuevo.
  def look_up
    return false if @looked_up || @evidence.any?

    @looked_up = true
    find_skill('knowledge')&.call('buscar_en_fuentes', { 'pregunta' => search_words })
    @seen.concat(@evidence)
    @evidence.any?
  end

  # Como pregunta la gente → como suele estar escrito («¿dónde están?» no encontraba «Dirección: Av. Carranza 1450»).
  COLLOQUIAL = { /\bd[oó]nde\s+(est[aá]|qued|se\s+(ubic|encuentr)|los\s+(encuentr|visit))|\bc[oó]mo\s+lleg/i => 'dirección ubicación',
                 /\b(a\s+)?qu[eé]\s+hora|\b(abren|cierran|atienden|abierto)\b/i => 'horario de atención',
                 /\b(deposit|transfer|pag[oau])/i => 'datos bancarios cuenta' }.freeze

  def search_words
    said = @last_customer.to_s
    [said, *COLLOQUIAL.filter_map { |pattern, words| words if said.match?(pattern) }].join(' ')
  end

  def confirmed?(text)
    check = Motor2::EvidenceCheck.new(account: @account).call(question: @last_customer, reply: text, evidence: known_text)
    @trace.event(:evidencia, "#{check['veredicto']}: #{check['falta']}") unless check['veredicto'] == 'EXACTA'
    check['veredicto'] == 'EXACTA'
  end

  def known_text
    said = Array(@said_before).compact_blank.presence&.then { |list| "YA LE DIJISTE: #{list.join(' | ')}" }
    [@config.function.known_facts(@conversation), *@evidence, *@config.function.company_business.values,
     said].compact_blank.join("\n---\n").first(8000)
  end

  def rewrite_with(messages, text, note)
    messages << { role: 'assistant', content: text } << { role: 'system', content: note }
    again = clean(run(messages))
    again.presence || text
  end
end
