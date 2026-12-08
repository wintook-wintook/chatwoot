# frozen_string_literal: true

# Escalamiento: cuánto tiempo de espera cuenta. Si la bandeja tiene horario laboral, solo el que cae en horario (en su
# zona horaria); si no, todo. Hasta 31 días hacia atrás.
#   Conversations::Escalation::WorkingTime.seconds(inbox, from, to) → segundos
module Conversations::Escalation::WorkingTime
  MAX_DAYS = 31

  module_function

  def seconds(inbox, from, to)
    return [to - from, 0].max unless inbox.working_hours_enabled?

    zone = ActiveSupport::TimeZone[inbox.timezone.presence || 'UTC'] || ActiveSupport::TimeZone['UTC']
    hours = inbox.working_hours.index_by(&:day_of_week)
    start = [from.in_time_zone(zone), to - MAX_DAYS.days].max
    finish = to.in_time_zone(zone)
    (start.to_date..finish.to_date).sum { |day| overlap(window(zone, day, hours[day.wday]), start, finish) }
  end

  def window(zone, day, hour)
    return if hour.nil? || hour.closed_all_day

    midnight = zone.local(day.year, day.month, day.day)
    return [midnight, midnight + 1.day] if hour.open_all_day
    return if hour.open_hour.nil? || hour.close_hour.nil?

    [midnight.change(hour: hour.open_hour, min: hour.open_minutes.to_i),
     midnight.change(hour: hour.close_hour, min: hour.close_minutes.to_i)]
  end

  def overlap(range, start, finish)
    return 0 unless range

    [[range.last, finish].min - [range.first, start].max, 0].max
  end
end
