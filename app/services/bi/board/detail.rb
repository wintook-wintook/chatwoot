# frozen_string_literal: true

# Tablero de control — el detalle de un indicador, siempre igual (Plan-Informes-BI, condición 1 del camino B): la
# tendencia de 12 periodos, contra el periodo anterior y contra el año pasado, el desglose por cada corte permitido, la
# lista del «quién», «¿cómo se calculó?» y la bitácora (revisiones y lo que se hizo). Sirve igual para un indicador
# guardado que para un pedido suelto (la vista previa del Constructor y lo que pregunta Dali).
class Bi::Board::Detail
  LOG = 20
  TOP = 10

  def initialize(ctx, spec, indicator: nil)
    @ctx = ctx
    @spec = spec.to_h.deep_stringify_keys
    @indicator = indicator
  end

  def call
    query = Bi::Query.new(@ctx, @spec.merge('compare' => 'previous'))
    result = query.run(series: true, rows: true)
    metric = query.metric
    out = { metric: metric.to_h, result: result, last_year: last_year, breakdowns: breakdowns(metric),
            evaluation: (Bi::Controls::Evaluate.new(@indicator || control_hash, result, metric: metric).call if @indicator || @spec['control']) }
    out.merge(log: log).compact
  end

  private

  def control_hash = @spec['control'].to_h

  def last_year
    r = Bi::Query.new(@ctx, @spec.merge('compare' => 'last_year')).run
    r['compare']
  end

  def breakdowns(metric)
    metric.dims.to_h do |dim|
      rows = Bi::Query.new(@ctx, @spec.merge('dimension' => dim)).run(top: TOP)['breakdown']
      [dim, rows]
    end
  end

  def log
    return nil unless @indicator

    checks = @indicator.bi_indicator_checks.order(created_at: :desc).limit(LOG)
                       .map { |c| { at: c.created_at, color: c.color, fired: c.fired, value: c.value, diagnosis: c.diagnosis } }
    actions = @indicator.bi_interventions.includes(:decided_by, bi_indicator: :bi_dashboard).order(created_at: :desc).limit(LOG)
                        .map { |i| Bi::Interventions.as_json(i) }
    { checks: checks, interventions: actions }
  end
end
