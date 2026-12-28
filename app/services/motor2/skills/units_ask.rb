# frozen_string_literal: true

# «Atención a prospectos» › Inventario de unidades (Motor2::Skills::Units) — lo que el código lee del mensaje del cliente
# para guiar la búsqueda (2026-12-15, reporte de Seminuevos Valera; sirve para cualquier inventario):
#   price_range  «entre 100 y 200 mil», «de 100 a 200 mil» → [100_000, 200_000]; «más de 300 mil» → [300_000, nil];
#                «menos de 200 mil» → [nil, 200_000] (un monto solo es su presupuesto: el tope)
#   wants_all?   «mándame todo el inventario», «¿me pasas tu inventario?», «todas las opciones», «¿qué carros tienes?» con «todos»
#   catalog?     «¿tienen catálogo?», «mándame las fotos de los autos» (fotos o catálogo en general, no de una unidad)
module Motor2::Skills::UnitsAsk
  NUM = '\d{1,3}(?:[.,]\d{3})*(?:[.,]\d+)?'
  UNIT = '(mil(?:l[oó]n(?:es)?)?|k|millones|mdp)'
  RANGE_RE = /(?:entre|de|desde)\s+\$?\s*(#{NUM})\s*#{UNIT}?\s+(?:y|a|hasta|al)\s+\$?\s*(#{NUM})\s*#{UNIT}?/i
  FROM_RE = /(?:m[aá]s\s+de|arriba\s+de|desde|m[ií]nimo|por\s+encima\s+de|a\s+partir\s+de)\s+\$?\s*#{NUM}/i
  ALL_RE = /\b(?:tod[oa]s?\s+(?:el|la|los|las|lo)\s+(?:inventario|opciones|unidades|autos|carros|coches|camionetas|
             que\s+tienes|que\s+tengan|que\s+hay|disponibles)|
             inventario\s+completo|lista\s+completa|
             (?:ver|mu[eé]strame|m[aá]ndame|p[aá]same)\s+todo\b(?!\s+(?:el|la)\s+(?:color|precio|dato|detalle))|
             (?:tu|su|el)\s+inventario\b(?!\s+(?:de|del|que|en|con)\b)|
             todo\s+lo\s+que\s+(?:tienes|tienen|hay)|todas\s+tus\s+opciones|todos\s+tus)\b/xi
  CATALOG_RE = /\b(?:cat[aá]logo|fotos?\s+de\s+(?:tod[oa]s|los|las)\s|ver\s+(?:las\s+)?fotos\b|m[aá]ndame\s+(?:las\s+)?fotos\b)/i

  module_function

  # [mínimo, máximo] que dijo (nil donde no dijo); nil si no dijo un monto.
  def price_range(text)
    text = text.to_s
    between = between(text)
    return between if between

    amounts = ContactTrackings::SheetNumbers.money(text)
    return nil if amounts.empty?

    text.match?(FROM_RE) ? [amounts.max, nil] : [nil, amounts.max]
  end

  # «entre 100 y 200 mil»: la unidad del segundo vale para el primero.
  def between(text)
    m = text.match(RANGE_RE)
    return nil unless m

    low = amount(m[1], m[2] || m[4])
    high = amount(m[3], m[4] || m[2])
    [low, high].sort if low && high
  end

  def amount(number, unit)
    ContactTrackings::SheetNumbers.money("#{number} #{unit}".strip).first || (number.delete(',').to_f if number.delete(',.').size >= 5)
  end

  def wants_all?(text) = text.to_s.match?(ALL_RE)

  def catalog?(text) = text.to_s.match?(CATALOG_RE)
end
