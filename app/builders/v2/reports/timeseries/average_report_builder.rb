# Informes (2026-12-07): «tiempo típico» (Reports::Typical, la mediana) en lugar del promedio, y `attention`: qué tanto
# se contesta a tiempo y lo que contestó la IA (Reports::AttentionRules).
class V2::Reports::Timeseries::AverageReportBuilder < V2::Reports::Timeseries::BaseTimeseriesBuilder
  ON_TIME = 5.minutes
  WITHIN_HOUR = 1.hour

  def timeseries
    grouped_typical_time = Reports::Typical.series(object_scope, average_value_key, group_by, range: range, time_zone: timezone)
    grouped_event_count = reporting_events.count
    grouped_event_count.each_with_object([]) do |element, arr|
      event_date, count = element
      arr << {
        value: grouped_typical_time[event_date] || 0,
        timestamp: event_date.in_time_zone(timezone).to_i,
        count: count
      }
    end
  end

  def aggregate_value
    Reports::Typical.value(object_scope, average_value_key)
  end

  # Contestadas en menos de 5 minutos y de 1 hora (por ciento, solo personas) y lo que contestó la IA.
  def attention
    people = events(Reports::AttentionRules::RESPONSE_NAMES)
    ai = events(Reports::AttentionRules::AI_NAMES.values)
    {
      responses_count: people.count,
      on_time_pct: Reports::Typical.within(people, average_value_key, ON_TIME),
      within_hour_pct: Reports::Typical.within(people, average_value_key, WITHIN_HOUR),
      ai_responses_count: ai.count,
      ai_reply_time: Reports::Typical.value(ai, average_value_key)
    }
  end

  private

  def event_name
    metric_to_event_name = {
      avg_first_response_time: :first_response,
      avg_resolution_time: :conversation_resolved,
      reply_time: :reply_time
    }
    metric_to_event_name[params[:metric].to_sym]
  end

  def object_scope
    events(event_name)
  end

  def events(names)
    scope.reporting_events.where(name: names, created_at: range)
  end

  def reporting_events
    @grouped_values = object_scope.group_by_period(
      group_by,
      :created_at,
      default_value: 0,
      range: range,
      permit: %w[day week month year hour],
      time_zone: timezone
    )
  end

  def average_value_key
    @average_value_key ||= params[:business_hours].present? ? :value_in_business_hours : :value
  end
end
