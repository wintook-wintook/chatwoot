# frozen_string_literal: true

# La hora del negocio para una campaña: la zona horaria de su bandeja. Las bandejas nacen en UTC (nadie lo eligió): esas
# cuentan como hora de México. Con UTC, «de 9 a 19 h» eran las 3 de la mañana a la 1 de la tarde: lo lanzado en la tarde
# no salía, y salía de madrugada (2026-12-12).
#
#   TrackingCampaigns::Zone.name(inbox) → 'America/Mexico_City' · TrackingCampaigns::Zone.for(inbox) → ActiveSupport::TimeZone
module TrackingCampaigns::Zone
  DEFAULT = 'America/Mexico_City'
  UNSET = ['', 'UTC', 'Etc/UTC'].freeze

  module_function

  def name(inbox)
    zone = inbox&.timezone.to_s
    UNSET.include?(zone) ? DEFAULT : zone
  end

  DAYS = %w[domingo lunes martes miércoles jueves viernes sábado].freeze

  # «lunes 14/12 a las 9:00», en la hora del negocio.
  def say(inbox, time)
    local = time.in_time_zone(self.for(inbox))
    "#{DAYS[local.wday]} #{local.strftime('%d/%m')} a las #{local.strftime('%-H:%M')}"
  end

  def for(inbox) = Time.find_zone(name(inbox)) || Time.find_zone(DEFAULT)
end
