# frozen_string_literal: true

# «Precio y ofertas paso a paso» — lo que se revisa del mensaje ya escrito (lo incluye Motor2::Skills::OfferSteps; lo corre
# Motor2::OfferGuard): que dé la oferta que toca, que no adelante, anuncie ni repita otra, y que no niegue las que sí hay.
module Motor2::Skills::OfferReview
  NOUN = Motor2::Skills::OfferReading::NOUN
  # «No contamos con una beca», «no tiene beca», «la beca no aplica para esta carrera».
  DENIAL = Regexp.new('\b(no|tampoco)\s+(hay|existen?|tiene[ns]?|tenemos|contamos\s+con|cuentan?\s+con|ofrecemos|ofrecen?|manejamos|manejan?|' \
                      "disponemos\\s+de)\\s+(\\p{L}+\\s+){0,3}#{NOUN}\\b|\\b#{NOUN}\\b[^.!?\\n]{0,40}\\bno\\s+" \
                      '(aplican?|existen?|est[aá]n?\s+disponibles?)|' \
                      "\\bsin\\s+#{NOUN}\\s+disponibles?|\\bno\\s+hay\\s+(un\\s+)?precio\\s+m[aá]s\\s+bajo", Regexp::IGNORECASE)

  # Qué corregir, o nil.
  def problem(text)
    return "Dijiste que no hay y sí hay. #{turn_note}" if denies?(text) && give_denied
    return "No diste lo que toca. #{offer_text}" if @granted && missing(text).any?

    wrong = out_of_turn(text)
    "#{wrong} #{only_note}" if wrong
  end

  # Sin las frases que adelantan, anuncian o niegan; con lo que toca si no lo dio.
  def corrected(text)
    kept = text.to_s.split("\n").map do |line|
      line.split(/(?<=[.!?])\s+/).reject { |sentence| out_of_turn(sentence) }.join(' ')
    end
    kept = kept.join("\n").gsub(/\n{3,}/, "\n\n").strip
    lacking = @granted ? missing(kept) : []
    return [kept, [*lacking.pluck(:text), link].compact.join("\n")].compact_blank.join("\n\n") if lacking.any?

    kept.presence || fallback
  end

  private

  def out_of_turn(text)
    return 'Va una sola oferta por mensaje y la anterior ya se la diste.' if repeats?(text)
    return "No digas que no hay #{offers_name}." if denies?(text)
    return if in_play(text).empty?
    return 'Adelantaste una oferta que todavía no toca.' if early?(text)

    "Todavía no se habla de #{offers_name}." if announces?(text)
  end

  # Niega ofertas de una opción a la que todavía le quedan.
  def denies?(text)
    title = @granted ? @granted[:title] : state['offer_now']
    return false if title.nil? || sheets[title].nil? || @exhausted

    shown(title) < sheets[title].steps.size && text.match?(DENIAL)
  end

  # Negarla quiere decir que el cliente preguntó por ella: se le da la que toca.
  def give_denied
    return false if @granted || @options || !@said.match?(Motor2::Skills::OfferReading::NAMES_OFFER)

    grant(state['offer_now'])
    @granted.present?
  end

  # Un monto o el nombre de una oferta que ninguna de las fichas de este turno permite todavía.
  def early?(text)
    titles = in_play(text)
    allowed = titles.map { |t| Motor2::OfferSheet.amounts(sheets[t].visible(shown(t))) }.reduce(Set.new, :|) | Motor2::OfferSheet.amounts(@said)
    advanced = titles.map { |t| shown(t) }.max
    titles.any? { |t| shown(t) == advanced && sheets[t].reveals?(text, shown(t), allowed: allowed) }
  end

  # Con puro precio dado, hablar de becas o descuentos es adelantarlas.
  # (Si preguntó por ellas sin decir de cuál, sí se puede hablar de que dependen de cuál le interese.)
  def announces?(text)
    return false if state['offer_asked']

    titles = in_play(text)
    return false if titles.empty? || @exhausted || titles.any? { |t| shown(t) > 1 }

    word = sheets[titles.first].offer_word_re
    word ? KnowledgeBase::StagedOffers.label(text).match?(word) : false
  end

  # Con la oferta que toca, nombrar también las que ya se le dieron es juntarlas.
  def repeats?(text)
    return false unless @granted

    plain = KnowledgeBase::StagedOffers.label(text)
    sheets[@granted[:title]].steps[1...(@granted[:step] - 1)].to_a.any? { |s| plain.include?(KnowledgeBase::StagedOffers.label(s[:label])) }
  end

  # Si al quitar lo adelantado no quedó nada: el precio normal de la ficha.
  def fallback
    title = in_play('').first
    title ? sheets[title].steps.first[:text] : ''
  end

  def only_note = @granted ? "Da solo esto: #{offer_text}" : 'Contesta lo que preguntó con el precio normal, sin decir si hay o no hay ofertas.'
end
