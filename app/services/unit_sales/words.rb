# frozen_string_literal: true

# Venta de unidades — cómo escribe el cliente lo que la empresa declaró (tipos, valores de lista y sus «también le dicen») y
# lo que hay en su inventario. Sirve para cualquier giro: las palabras salen de la cuenta, aquí no hay ninguna de un negocio.
#   named?   plural, género y espacios de más o de menos: «pick ups», «pickups» → «pick up»; «automático» → «automática»
#   either   una palabra suelta en masculino y femenino: «blanca» → ['blanca', 'blanco']
#   closest  una falta de dedo en una palabra larga que no existe: «picups» → «pickup», «toyta» → «toyota»
module UnitSales::Words
  MIN_GENDER = 4
  MIN_TYPO = 5
  LONG_WORD = 8 # desde aquí se toleran dos letras

  module_function

  # term y text ya van sin acentos ni signos (UnitSales::AgentSearch.plain).
  def pattern(term)
    parts = term.split
    body = parts.each_with_index.map { |word, i| i == parts.size - 1 ? ending(word) : Regexp.escape(word) }.join('\s*')
    /(?<![a-z0-9])#{body}(?![a-z0-9])/
  end

  def ending(word)
    return Regexp.escape(word) if word.match?(/\d/)
    return "#{Regexp.escape(word[0..-2])}[ao]s?" if word.size > MIN_GENDER && word.match?(/[ao]\z/)

    "#{Regexp.escape(word)}(?:e?s)?"
  end

  def either(word)
    return [word] unless word.size >= MIN_GENDER && word.match?(/\A[a-z]+[ao]\z/)

    ["#{word[0..-2]}a", "#{word[0..-2]}o"]
  end

  # words: { 'pickup' => lo que significa }. Lo que significa la más cercana (misma primera letra); si dos igual de cercanas
  # significan cosas distintas, no se adivina (nil).
  def closest(word, words)
    return if word.size < MIN_TYPO || word.match?(/\d/)

    meanings = nearest(word, words).map(&:last).uniq
    meanings.first if meanings.one?
  end

  # [[palabra, significado]] de las que quedan más cerca, si alguna queda bastante cerca.
  def nearest(word, words)
    allowed = word.size >= LONG_WORD ? 2 : 1
    near = words.select { |candidate, _| comparable?(word, candidate) }.group_by { |candidate, _| distance(word, candidate) }
    near.select { |far, _| far <= allowed }.min_by(&:first)&.last.to_a
  end

  def comparable?(word, candidate) = candidate.size >= MIN_TYPO - 1 && candidate[0] == word[0] && !candidate.match?(/\d/)

  # Tal cual o sin su plural, lo que quede más cerca.
  def distance(word, candidate)
    [word, word.delete_suffix('s')].uniq.map { |form| DidYouMean::Levenshtein.distance(form, candidate) }.min
  end
end
