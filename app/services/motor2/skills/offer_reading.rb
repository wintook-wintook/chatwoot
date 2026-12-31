# frozen_string_literal: true

# «Precio y ofertas paso a paso» — qué pidió el cliente y de cuál opción (lo incluye Motor2::Skills::OfferSteps). La revisión con IA
# (Motor2::OfferReader) interpreta y el código decide:
#   - despedirse, o preguntar cuánto cuesta algo, nunca es pedir una oferta;
#   - un nombre que comparten varias («administración») es la que ya se platicó; si ninguna, se le pregunta cuál;
#   - si la revisión falla, las palabras de siempre.
#   - si pidió una oferta sin decir de cuál y se le preguntó, su respuesta («trabajo social») es para esa oferta.
#   memoria: state['offer_options'] = las opciones entre las que se le preguntó · state['offer_asked'] = lo que pidió sin decir de cuál
module Motor2::Skills::OfferReading
  NOUN = '(becas?|descuentos?|promoci[oó]n(es)?|promos?|rebajas?|ofertas?|apoyos?\s+econ[oó]micos?|facilidades)'
  # Dice que es caro o que no puede.
  TOO_MUCH = /\b(car[oa]s?|car[ií]sim[oa]|costos[oa]s?|elevad[oa]s?|no\s+me\s+alcanza|no\s+(lo\s+)?puedo\s+pagar|
              (es|son|est[aá])\s+(mucho|demasiado|muy\s+alto)|fuera\s+de\s+(mi\s+)?presupuesto|se\s+(me\s+)?sale\s+de\s+(mi\s+)?presupuesto)\b/xi
  # Pide otra cosa: «¿hay descuento?», «¿otra beca?», «algo más barato», «¿es lo menos?».
  WANTS_LESS = Regexp.new("\\b(hay|tienen?|tendr[aá]n?|manejan?|ofrecen?|dan|existen?)\\s+(\\p{L}+\\s+){0,2}#{NOUN}\\b|" \
                          "\\b(alg[uú]n|alguna|otr[oa]s?|m[aá]s|una?|y\\s+(las?|los?))\\s+(\\p{L}+\\s+)?#{NOUN}\\b|" \
                          "\\bqu[eé]\\s+(otr[oa]s?\\s+)?#{NOUN}\\b|\\A\\W*(las?\\s+|los?\\s+)?#{NOUN}\\W*\\z|" \
                          '\bm[aá]s\s+(barat|econ[oó]mic|accesibl)|\b(baja|mejora)\p{L}*\s+(el\s+|ese\s+)?precio|' \
                          '\blo\s+menos\b|\bmenos\s+(precio|costo)\b|\botra\s+opci[oó]n\s+de\s+(pago|precio)',
                          Regexp::IGNORECASE)
  NAMES_OFFER = Regexp.new("\\b#{NOUN}\\b", Regexp::IGNORECASE)
  # «¿Y el título cuánto cuesta?»: pregunta un precio, no pide que baje.
  ASKS_PRICE = /\bcu[aá]nto\s+(me\s+)?(cuesta|cuestan|vale|valen|sale|es|cobran)\b|\bqu[eé]\s+(precio|costo)\b/i
  CHEAPER = /\b(menos|barat\p{L}*|econ[oó]mic\p{L}*|baj\p{L}*|rebaj\p{L}*)\b/i

  # ¿El cliente objeta el precio o pide pagar menos? (sin la revisión con IA)
  def self.asks_less?(text) = text.to_s.match?(TOO_MUCH) || text.to_s.match?(WANTS_LESS)

  private

  # Deja @named (la opción de la que habla, o varias si no se sabe), @wants (:less, :offer o nil) y @options (entre cuáles preguntar).
  def understand(history)
    @said = unanswered(history)
    @last_said = last_said(history)
    read = reading(history)
    @named = resolve(named_in(@said), known(read))
    @options = @named if @named.size > 1 && doubtful?
    @wants = wanted(read) || pending_wish
    state['offer_options'] = @options
    state['offer_asked'] = (@wants.to_s if @wants && no_option?)
  end

  def last_said(history) = Array(history).reverse.find { |m| m[:role].to_s == 'assistant' }.to_h[:content].to_s

  # No se sabe de cuál habla.
  def no_option? = @options.present? || (@named.empty? && state['offer_now'].blank?)

  # Lo que pidió en el mensaje anterior sin decir de cuál, si ahora ya lo dijo.
  def pending_wish = (state['offer_asked'].to_s.presence&.to_sym if @named.one? && !Motor2::Goodbye.said?(@said))

  # La que entendió la revisión, si la nombró en su mensaje o ya se había platicado (si no, la adivinó).
  def known(read)
    title = read&.dig(:option)
    title if sheets.key?(title) && (discussed?(title) || named_in(@said).include?(title) || words_said?(read[:words]))
  end

  def discussed?(title) = title == state['offer_now'] || given(title).positive? || Array(state['offer_options']).include?(title)

  # «becas» no nombra una carrera.
  def words_said?(text)
    return false if text.blank? || text.match?(NAMES_OFFER)

    KnowledgeBase::Selection.key(@said).include?(KnowledgeBase::Selection.key(text))
  end

  # Un recordatorio o una despedida no se revisan.
  def reading(history)
    return if @turn.attempt? || @said.blank? || Motor2::Goodbye.said?(@said)

    Motor2::OfferReader.new(account: config.account).call(options: sheets.keys, history: history)
  end

  def wanted(read)
    return if @turn.attempt? || Motor2::Goodbye.said?(@said) || only_asks_price?
    return read[:wants] if read
    return unless Motor2::Skills::OfferReading.asks_less?(@said)

    @said.match?(NAMES_OFFER) ? :offer : :less
  end

  def only_asks_price? = @said.match?(ASKS_PRICE) && !@said.match?(Regexp.union(TOO_MUCH, NAMES_OFFER, CHEAPER))

  # named: las que nombró según sus palabras; read: la que entendió la revisión.
  def resolve(named, read)
    return named.size < 2 ? certain(named, read) : among(named, read) if read

    named.size > 1 ? among(named, nil) : named
  end

  # Nombró una y la revisión entendió otra: solo si también la nombró («¿la de psicología aplica en derecho?»).
  def certain(named, read)
    return [read] if named.empty? || title_words[read].intersect?(words(@said))

    named
  end

  # Varias con ese nombre: la de ahora, la que ya se platicó o la que él escogió de las que se le mostraron; si no, no se adivina.
  def among(named, read)
    talked = named.select { |title| given(title).positive? }
    return [state['offer_now']] if named.include?(state['offer_now'])
    return talked if talked.one?
    return [read] if read && (talked.include?(read) || shown_to_him?(read))

    named
  end

  # Se le preguntó cuál, o la escribió como venía en la lista que se le acaba de dar («• Administración»).
  def shown_to_him?(title)
    said = KnowledgeBase::Selection.key(@said)
    Array(state['offer_options']).include?(title) || @last_said.lines.any? { |line| KnowledgeBase::Selection.key(line) == said }
  end

  # Comparten algo más que la primera palabra («licenciatura»): ahí sí hace falta saber cuál.
  def doubtful?
    first = title_words.values.filter_map(&:first)
    words(@said).intersect?((@named.flat_map { |title| title_words[title] } - first))
  end

  # Lo que el cliente escribió desde el último mensaje del agente (puede mandar varios seguidos).
  def unanswered(history)
    Array(history).reverse.take_while { |m| m[:role].to_s != 'assistant' }.select { |m| m[:role].to_s == 'user' }
                  .reverse.map { |m| m[:content].to_s }.join("\n")
  end
end
