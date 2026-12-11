# frozen_string_literal: true

# Tablero de control — los periodos. Se guarda el NOMBRE («este mes»), no las fechas: el tablero siempre se ve al día.
# Los de Sales::Period más hoy, semanas y los últimos 7 y 30 días. Para comparar a la misma altura (lo que va de este
# mes contra lo mismo del mes pasado) y para la tendencia de 12 periodos.
module Bi::Period
  NAMES = (Sales::Period::NAMES + %w[today this_week last_week last_7_days last_30_days]).freeze
  SHIFT = { 'today' => 1.day, 'this_week' => 1.week, 'last_week' => 1.week, 'last_7_days' => 7.days,
            'last_30_days' => 30.days, 'this_quarter' => 3.months, 'last_quarter' => 3.months,
            'this_year' => 1.year, 'last_year' => 1.year }.freeze
  GRAIN = { 'today' => 'day', 'this_week' => 'week', 'last_week' => 'week', 'last_7_days' => 'day',
            'last_30_days' => 'week' }.freeze

  module_function

  def name(value) = NAMES.include?(value.to_s) ? value.to_s : 'this_month'

  def range(period, zone:, from: nil, to: nil)
    return Sales::Period.range(period, zone: zone, from: from, to: to) if from.present? && to.present?

    period = name(period)
    return Sales::Period.range(period, zone: zone) if Sales::Period::NAMES.include?(period)

    own_range(period, Time.current.in_time_zone(zone))
  end

  # Los que no tiene Sales::Period.
  def own_range(period, now)
    case period
    when 'today' then now.all_day
    when 'this_week' then now.all_week
    when 'last_week' then (now - 1.week).all_week
    when 'last_7_days' then (now - 6.days).beginning_of_day..now.end_of_day
    else (now - 29.days).beginning_of_day..now.end_of_day
    end
  end

  # Lo que ya pasó del rango (para no comparar un mes a medias contra uno completo).
  def elapsed(range) = range.begin..[range.end, Time.current].min

  def shift(period, compare) = compare.to_s == 'last_year' ? 1.year : SHIFT.fetch(name(period), 1.month)

  # El periodo anterior (o el del año pasado) a la misma altura.
  def previous(range, period, compare)
    step = shift(period, compare)
    current = elapsed(range)
    (current.begin - step)..(current.end - step)
  end

  def grain(period) = GRAIN.fetch(name(period), 'month')

  # Los últimos `count` periodos del tamaño del grano, el último es el actual.
  def buckets(period, zone:, count: 12)
    now = Time.current.in_time_zone(zone)
    case grain(period)
    when 'day' then (0...count).map do |i|
                      d = now - i.days
                      d.all_day
                    end.reverse
    when 'week' then (0...count).map do |i|
                       d = now - i.weeks
                       d.all_week
                     end.reverse
    else (0...count).map do |i|
           d = now - i.months
           d.all_month
         end.reverse
    end
  end

  def label(range) = { from: range.begin.to_date.iso8601, to: range.end.to_date.iso8601 }
end
