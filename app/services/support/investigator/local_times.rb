# Las revisiones que pide el investigador dicen sus horas en UTC (Support::Investigator::DaliChecks). Antes de decírselas a la persona se pasan a
# la hora de su empresa: la de la mayoría de sus bandejas. Solo el formato de las revisiones: «31/12 a las 02:30».
module Support::Investigator::LocalTimes
  STAMP = %r{\b(\d{2})/(\d{2})(/\d{4})?( a las | )(\d{2}):(\d{2})\b}
  DEFAULT = 'America/Mexico_City'.freeze

  module_function

  def call(text, account)
    zone = zone_of(account)
    text.to_s.gsub(STAMP) do
      day, month, year, middle, hour, minute = Regexp.last_match.captures
      utc = near(day.to_i, month.to_i, year, hour.to_i, minute.to_i) or next Regexp.last_match[0]
      utc.in_time_zone(zone).strftime("%d/%m#{'/%Y' if year}#{middle}%H:%M")
    end
  end

  def zone_of(account)
    name = account.inboxes.group(:timezone).count.except(nil, '', 'UTC').max_by(&:last)&.first
    ActiveSupport::TimeZone[name || DEFAULT] || ActiveSupport::TimeZone[DEFAULT]
  end

  # Sin año, el más cercano a hoy: en diciembre, «04/01» es del que viene.
  def near(day, month, year, hour, minute)
    now = Time.current.utc
    years = year ? [year.delete('/').to_i] : [now.year - 1, now.year, now.year + 1]
    years.filter_map { |each| Time.utc(each, month, day, hour, minute) if Date.valid_date?(each, month, day) }.min_by { |time| (time - now).abs }
  end
end
