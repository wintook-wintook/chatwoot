# frozen_string_literal: true

# Asistente (Dali) — una guía larga dividida por temas: cada parte lleva `part_of: <guía general>`.
# En la búsqueda (Assistant::Guides.search) las partes compiten juntas, como si fueran una sola guía: ocupan un solo
# lugar, con la parte que mejor encaja, y las demás van en `related` por si la respuesta está en otra.
# (Sueltas, cada parte junta menos puntos que la guía completa y dejaba de salir entre las 3 primeras.)
module Assistant::GuideFamily
  module_function

  # → [[partes, puntos], …], una entrada por familia (una guía sin partes es su propia familia).
  def scored(guides, words)
    guides.group_by(&:family).values.map { |parts| [parts, score(parts, words)] }
  end

  def score(parts, words)
    Assistant::Guides.score(parts.one? ? parts.first : joined(parts), words)
  end

  # La parte con más puntos; si empatan, la general.
  def result(parts, words)
    best = parts.max_by { |guide| [Assistant::Guides.score(guide, words), guide.part_of ? 0 : 1] }
    related = (parts - [best]).map { |guide| { key: guide.key, title: guide.title } }
    { key: best.key, title: best.title, summary: best.summary, related: related.presence }.compact
  end

  def joined(parts)
    Assistant::Guides::Guide.new(title: parts.map(&:title).join(' '), keywords: parts.flat_map(&:keywords),
                                 body: parts.map(&:body).join("\n"))
  end
end
