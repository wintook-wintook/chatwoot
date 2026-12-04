# Plan-Servicio-Taller-Equipos T6 — mantenimiento por uso (cada N km u horas): con las lecturas del equipo estima
# cuánto lleva hoy (la última lectura más el uso promedio por día desde entonces) y si ya toca, con
# LEAD_SHARE de anticipación (5 % del intervalo: «cada 250 horas» avisa a las 237.5).
#
#   usage = MaintenancePlans::Usage.new(plan)
#   usage.estimate     → 12_340.0 (o nil sin lecturas)
#   usage.due?         → true si la estimación ya llegó al próximo servicio (menos la anticipación)
#   usage.due_on       → la fecha estimada en que llega (para la lista), o nil
class MaintenancePlans::Usage
  LEAD_SHARE = 0.05
  WINDOW = 180.days

  def initialize(plan, today: Date.current)
    @plan = plan
    @asset = plan.customer_asset
    @today = today
  end

  def applies? = @plan.every_usage.to_i.positive? && @plan.next_due_usage.present? && @asset.present?

  def estimate
    return if @asset&.meter_value.nil?

    days = @asset.meter_read_at ? (@today - @asset.meter_read_at.to_date).to_i : 0
    (@asset.meter_value.to_d + (daily_rate * days.clamp(0, 365))).round(1).to_f
  end

  def due?
    applies? && estimate.present? && estimate >= @plan.next_due_usage.to_d - (@plan.every_usage * LEAD_SHARE)
  end

  def due_on
    return unless applies? && estimate && daily_rate.positive?

    remaining = @plan.next_due_usage.to_d - estimate.to_d
    remaining.positive? ? @today + (remaining / daily_rate).ceil : @today
  end

  # Uso promedio por día con las lecturas de los últimos WINDOW días (0 con menos de dos).
  def daily_rate
    @daily_rate ||= begin
      readings = @asset.equipment_readings.where(read_at: WINDOW.ago..).order(:read_at).to_a
      first = readings.first
      last = readings.last
      days = first && last ? (last.read_at.to_date - first.read_at.to_date).to_i : 0
      days.positive? && last.value > first.value ? ((last.value - first.value) / days) : BigDecimal('0')
    end
  end
end
