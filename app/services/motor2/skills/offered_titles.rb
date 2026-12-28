# frozen_string_literal: true

# Motor 2.0 — cuáles de las opciones de una búsqueda sí salieron en el mensaje (Motor2::Skills::OfferList). El modelo no
# copia el título igual («VOLKSWAGEN JETTA 2017 GRIS AUTOMATICO» → «Jetta 2017 gris»), así que se busca renglón por renglón lo
# que distingue a cada una: sus números y su palabra menos común entre las de la página.
#   Motor2::Skills::OfferedTitles.in(texto, [{ id: 1, title: 'Kia Forte 2021' }]) → [1]
module Motor2::Skills::OfferedTitles
  ENOUGH = 0.5
  ALMOST = 0.75

  module_function

  def in(text, options)
    lines = text.to_s.split("\n").map { |line| words(line) }.reject(&:empty?)
    groups = options.group_by { |o| words(o[:title]) }
    # Dos con el mismo título: tantas como renglones lo digan.
    found_lines(lines, groups.keys, options).flat_map { |title, found| groups[title].first(found.size).pluck(:id) }
  end

  # { título => renglones que lo dicen }
  def found_lines(lines, titles, options)
    common = options.flat_map { |o| words(o[:title]).uniq }.tally
    sure = titles.index_with { |title| lines.select { |line| said?(line, title, common) } }
    free = lines - sure.values.flatten(1)
    sure.to_h { |title, found| [title, found.presence || free.select { |line| almost?(line, title) }] }
  end

  # El modelo corrigió una palabra mal capturada («AUTIMATICO»): casi todo el título, con sus números, en un renglón que no es
  # de otra opción.
  def almost?(line, title) = numbers_in?(title.grep(/\d/), line) && (title.uniq & line).size >= title.uniq.size * ALMOST

  # Con un nombre que ninguna otra tiene basta la mitad del título; si lo comparte («Jetta 2017» y «Jetta 2019», «Lote 3» y
  # «Lote 27»), van todos sus números.
  def said?(line, title, common)
    numbers, names = title.partition { |w| w.match?(/\d/) }
    own, least = rarest(names, common)
    return false unless own.empty? || own.intersect?(line)

    numbers_in?(numbers, line) || ((least == 1 || numbers.empty?) && half?(title.uniq, line))
  end

  # [las palabras que menos se repiten entre las de la página, cuántas la tienen]
  def rarest(names, common)
    least = names.map { |w| common[w].to_i }.min
    [names.select { |w| common[w].to_i == least }, least]
  end

  def half?(title, line) = (title & line).size >= title.size * ENOUGH

  # Cuántas veces va cada número: «Mz 3 Lote 3» no es «Mz 3 Lote 27».
  def numbers_in?(numbers, line) = numbers.any? && numbers.tally.all? { |number, times| line.count(number) >= times }

  # Sin «de», «y», «el»…: no distinguen nada.
  def words(text)
    UnitSales::AgentSearch.plain(text).split.map { |w| w.delete_suffix('.') }.select { |w| w.size > 2 || w.match?(/\d/) }
  end
end
