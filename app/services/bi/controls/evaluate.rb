# frozen_string_literal: true

# Tablero de control — el semáforo de un indicador (Plan-Informes-BI: «primero el control»). De su control y del
# resultado de Bi::Query saca el color, la meta, el porcentaje y una frase que lo explica.
#
# control (bi_indicators.control):
#   mode     goal (contra una meta) · vs_previous · vs_last_year (sin meta: contra el pasado) · trend (tres periodos
#            seguidos empeorando)
#   goal     { source: fixed|budget|suggested, value: n } — budget: la del presupuesto de ventas; suggested: el
#            promedio de los últimos 12 periodos (si no hay historia, queda informativo)
#   pace     true: en una métrica del periodo (ventas del mes) la meta se compara a la altura del periodo
#   yellow / red   con meta: % de la meta abajo del que es amarillo / rojo (por omisión 90 / 75). Si bajar es bueno, la
#            meta es un tope: verde abajo, amarillo al llegar (desde el `yellow` % del tope), rojo al pasarlo
#   drop     sin meta: { yellow: 10, red: 20 } cuánto % empeoró contra el pasado
#
# Sin control → gray (informativo). Sin dato suficiente → gray con la razón.
class Bi::Controls::Evaluate
  DEFAULTS = { 'yellow' => 90, 'red' => 75, 'drop' => { 'yellow' => 10, 'red' => 20 } }.freeze

  def initialize(indicator_or_control, result, metric:)
    @control = (indicator_or_control.respond_to?(:control) ? indicator_or_control.control : indicator_or_control).to_h
    @control = DEFAULTS.merge(@control) if @control.present?
    @result = result.to_h.deep_stringify_keys
    @metric = metric
  end

  def call
    return gray('informative') if @control.blank?
    return gray('no_data') if value.nil?

    case mode
    when 'vs_previous', 'vs_last_year' then against_past
    when 'trend' then trend
    else against_goal
    end
  end

  def mode = @control['mode'].presence || (@control['goal'].present? ? 'goal' : 'vs_previous')

  private

  def value = @result['value']

  def down? = @metric.down_is_good?

  def gray(reason, extra = {}) = { color: 'gray', reason: I18n.t("bi.reasons.#{reason}") }.merge(extra)

  # ── Contra la meta ───────────────────────────────────────────────────────────
  def goal_value
    goal = @control['goal'].to_h
    case goal['source']
    when 'budget' then @result['goal']
    when 'suggested' then goal['value'].presence || Bi::Controls::SuggestedGoal.from_series(@result['series'], @metric)
    else goal['value']
    end&.to_f
  end

  def target
    goal = goal_value
    return goal unless goal && @control['pace'] && @metric.flow? && @result['elapsed_percent']

    (goal * @result['elapsed_percent'].to_f / 100).round(2)
  end

  def against_goal
    goal = goal_value
    return gray('no_goal') if goal.nil? || (!down? && goal.zero?)

    aim = target
    pct = goal_pct(aim)
    { color: goal_color(pct), goal: goal, target: aim, pct: pct,
      reason: I18n.t("bi.reasons.goal_#{down? ? 'down' : 'up'}", pct: pct.round, target: aim) }
  end

  # Qué % de la meta (o del tope) lleva. Con tope 0: 0 % si va en 0 y cualquier cosa lo pasa.
  def goal_pct(aim)
    return (value.to_f * 100 / aim).round(1) unless aim.to_f.zero?
    return (down? ? 0.0 : 100.0) if value.to_f.zero?

    down? ? 999.0 : 100.0
  end

  def goal_color(pct)
    return tope_color(pct) if down?
    return 'green' if pct >= @control['yellow'].to_f
    return 'yellow' if pct >= @control['red'].to_f

    'red'
  end

  # Si bajar es bueno, la meta es un tope: verde abajo, amarillo al llegar (desde el `yellow` %, 90 por omisión), rojo
  # al pasarlo.
  def tope_color(pct)
    return 'red' if pct > 100
    return 'yellow' if pct >= @control['yellow'].to_f

    'green'
  end

  # ── Contra el pasado (sin meta) ──────────────────────────────────────────────
  def against_past
    change = @result.dig('compare', 'change_pct')
    return gray('no_history') if change.nil?

    worse = down? ? change.to_f : -change.to_f
    drop = @control['drop'].to_h
    { color: level(worse, drop['yellow'].to_f, drop['red'].to_f), pct: change, reason: past_reason(change.to_f) }
  end

  def past_reason(change)
    against = I18n.t("bi.against.#{mode == 'vs_last_year' ? 'last_year' : 'previous'}")
    I18n.t("bi.reasons.#{change >= 0 ? 'up' : 'down'}_vs", pct: change.abs.round, against: against)
  end

  # green · yellow (desde `yellow`) · red (desde `red`)
  def level(amount, yellow, red)
    return 'red' if amount >= red
    return 'yellow' if amount >= yellow

    'green'
  end

  # ── Tendencia: periodos completos seguidos empeorando ────────────────────────
  def trend
    points = Array(@result['series']).filter_map { |p| p['value'] }[0...-1].last(4)
    return gray('no_history') if points.size < 3

    streak = points.each_cons(2).map { |a, b| worse?(a.to_f, b.to_f) }.reverse.take_while(&:itself).size
    { color: level(streak, 2, 3), reason: I18n.t('bi.reasons.trend', n: streak) }
  end

  def worse?(before, now) = down? ? now > before : now < before
end
