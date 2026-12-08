# frozen_string_literal: true

# Informes de conversaciones (2026-12-07): el «tiempo típico» (la mediana) en lugar del promedio. Una sola conversación
# que tardó semanas ya no descompone el número: la mitad de las respuestas fueron más rápidas que esto.
#
#   Reports::Typical.value(events, :value)                       → 42.0 (segundos) o nil
#   Reports::Typical.grouped(events, :user_id, :value)            → { 3 => 42.0, … }
#   Reports::Typical.series(events, :value, 'day', range:, time_zone:) → { fecha => 42.0, … } (las mismas fechas que groupdate)
#   Reports::Typical.within(events, :value, 5.minutes)            → 80 (por ciento) o nil
module Reports::Typical
  module_function

  def sql(column)
    Arel.sql("PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY reporting_events.#{column.to_s.delete('^a-z_')})")
  end

  def value(events, column)
    events.unscope(:order).pick(sql(column))&.to_f
  end

  def grouped(events, key, column)
    events.unscope(:order).group(key).pluck(Arel.sql(key.to_s.include?('.') ? key.to_s : "reporting_events.#{key}"), sql(column))
          .to_h.transform_values(&:to_f)
  end

  # Por día, semana, mes, año u hora, con las mismas llaves y huecos en 0 que el resto de las gráficas.
  def series(events, column, period, range:, time_zone:)
    rows = events.unscope(:order).pluck(:created_at, column)
    buckets = rows.group_by_period(period, range: range, time_zone: time_zone, permit: %w[day week month year hour], &:first)
    buckets.transform_values { |list| median(list.map(&:last)) || 0 }
  end

  def median(values)
    sorted = values.compact.map(&:to_f).sort
    return nil if sorted.empty?

    mid = sorted.size / 2
    sorted.size.odd? ? sorted[mid] : (sorted[mid - 1] + sorted[mid]) / 2
  end

  # Para leerlo (Dali): «45 s», «12 min», «3 h», «2 días».
  def text(seconds)
    return 'sin dato' unless seconds

    s = seconds.to_f
    return "#{s.round} s" if s < 60
    return "#{(s / 60).round} min" if s < 3600
    return "#{(s / 3600).round(1).to_s.delete_suffix('.0')} h" if s < 86_400

    "#{(s / 86_400).round(1).to_s.delete_suffix('.0')} días"
  end

  # Por ciento de los eventos que no pasaron de `limit` segundos.
  def within(events, column, limit)
    total = events.count
    return nil if total.zero?

    ((events.where(column => ..limit.to_i).count * 100.0) / total).round
  end
end
