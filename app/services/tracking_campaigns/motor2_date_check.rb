# frozen_string_literal: true

# Campaña con IA — las fechas en la revisión antes de lanzar (TrackingCampaigns::Motor2Check): el evento al que se
# invita, la vigencia de la promoción y la ventana (inicio y fin). El borrador se guarda aunque una fecha ya pasó
# (TrackingCampaigns::Motor2Form no guarda ese fin); aquí sale en rojo para que no se lance así.
#
#   check = TrackingCampaigns::Motor2DateCheck.new(campaign)
#   check.event(event) → [level, text] del evento (nil si está bien) · check.validity / check.window → [key, level, text] o nil
class TrackingCampaigns::Motor2DateCheck
  ZONE = 'America/Mexico_City'

  def initialize(campaign)
    @campaign = campaign
    @brief = campaign.brief.to_h
  end

  # Invitar: el evento ya pasó, ya empezó o empieza antes de que salga la campaña.
  def event(event)
    starts = event.starts_at
    return nil unless starts
    return ['error', "El evento «#{event.name}» ya pasó: elige otro evento."] if starts < Time.current.in_time_zone(ZONE).beginning_of_day
    return ['error', "El evento ya empezó: «#{event.name}» empezó #{at(starts)}. Elige otro evento."] if starts <= Time.current
    return ['error', "El evento «#{event.name}» empieza antes de que salga la campaña: adelanta el inicio."] if before_start?(starts)

    nil
  end

  # Ofrecer y Reactivar: la vigencia de la promoción (brief valid_until).
  def validity
    return nil unless %w[offer reactivate].include?(@brief['kind'])

    limit = TrackingCampaigns::OfferProducts.ends_at(@brief['valid_until'])
    return nil unless limit
    return [:validity, 'error', "La vigencia ya venció (#{@brief['valid_until']}): cámbiala o bórrala."] if limit <= Time.current
    return [:validity, 'error', 'La vigencia vence antes de que salga la campaña: cámbiala o adelanta el inicio.'] if before_start?(limit)

    nil
  end

  def window
    return [:window, 'error', 'La fecha de fin ya pasó.'] if @campaign.ends_at && @campaign.ends_at <= Time.current
    return [:window, 'error', 'La fecha de fin es antes del inicio.'] if @campaign.ends_at && before_start?(@campaign.ends_at)

    start = @campaign.scheduled_for
    [:window, 'ok', start && start > Time.current ? "Empieza el #{at(start)}." : 'Empieza en cuanto la lances.']
  end

  private

  def before_start?(time) = @campaign.scheduled_for.present? && time <= @campaign.scheduled_for

  def at(time) = I18n.l(time.in_time_zone(ZONE), format: :short)
end
