# frozen_string_literal: true

# Tablero de control — la meta sugerida con la historia: el promedio de los periodos completos que tienen dato (hasta
# 12). Sin historia (menos de 3 periodos con dato distinto de cero) no se sugiere: el indicador queda informativo hasta
# tenerla. Lo que se cuenta (casos, tareas, clientes) se sugiere en enteros.
module Bi::Controls::SuggestedGoal
  MIN_POINTS = 3

  module_function

  def from_series(series, metric = nil)
    values = closed_values(series)
    return nil if values.count(&:nonzero?) < MIN_POINTS

    average = values.sum / values.size
    metric&.unit == 'count' ? [average.round, 1].max.to_f : average.round(2)
  end

  # Los valores de los periodos ya cerrados (el último es el que corre).
  def closed_values(series)
    Array(series).map { |p| p.respond_to?(:to_h) ? p.to_h.stringify_keys['value'] : p }[0...-1].compact.map(&:to_f)
  end

  def for(ctx, spec)
    query = Bi::Query.new(ctx, spec)
    result = query.run(series: true)
    metric = Bi::Catalog.find(spec['metric'] || spec[:metric])
    { value: from_series(result['series'], metric), points: Array(result['series']).count { |p| p['value'] } - 1,
      grain: Bi::Period.grain(query.period) }
  end
end
