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

  # Ofrecer, Generar citas y Reactivar: la vigencia de la promoción (brief valid_until).
  def validity
    return nil unless TrackingCampaigns::CampaignKit::INTEREST_KINDS.include?(@brief['kind'])

    limit = TrackingCampaigns::OfferProducts.ends_at(@brief['valid_until'])
    return nil unless limit
    return [:validity, 'error', "La vigencia ya venció (#{@brief['valid_until']}): cámbiala o bórrala."] if limit <= Time.current
    return [:validity, 'error', 'La vigencia vence antes de que salga la campaña: cámbiala o adelanta el inicio.'] if before_start?(limit)

    nil
  end

  def window
    return [:window, 'error', 'La fecha de fin ya pasó.'] if @campaign.ends_at && @campaign.ends_at <= Time.current
    return [:window, 'error', 'La fecha de fin es antes del inicio.'] if @campaign.ends_at && before_start?(@campaign.ends_at)

    start_item([@campaign.scheduled_for, Time.current].compact.max)
  end

  # Cuándo sale de verdad el primer mensaje, o nil si sale en cuanto se lanza (o si la bandeja nunca abre).
  def sends
    start = [@campaign.scheduled_for, Time.current].compact.max
    real = TrackingCampaigns::Schedule.new(@campaign).motor2_time(start)
    at(real) if real && real > 1.minute.from_now
  end

  # La fecha que eligieron, si por el horario sale otra («Pediste el domingo… sale el lunes»); nil si coinciden o es «ahora».
  def asked
    start = @campaign.scheduled_for
    return unless start && start > 1.minute.from_now && !@campaign.continuous?

    real = TrackingCampaigns::Schedule.new(@campaign).motor2_time(start)
    at(start) if real && real > start + 1.minute
  end

  # Fuera de horario no sale nada: hay que decir cuándo, o parece que la campaña no funcionó.
  def start_item(start)
    real = TrackingCampaigns::Schedule.new(@campaign).motor2_time(start)
    return [:window, 'error', 'La bandeja está cerrada todos los días: nunca saldría. Revisa su horario de atención.'] unless real
    return [:window, 'error', "Por el horario saldría el #{at(real)}, después de la fecha de fin."] if @campaign.ends_at && real > @campaign.ends_at
    return [:window, 'warning', outside(start, real)] if real > start + 1.minute && !@campaign.continuous?

    [:window, 'ok', start > 1.minute.from_now ? "Empieza el #{at(start)}." : 'Empieza en cuanto la lances.']
  end

  private

  def outside(start, real)
    later = start > 1.minute.from_now
    "#{later ? "El #{at(start)}" : 'Ahorita'} es fuera de horario: los mensajes salen el #{at(real)}. " \
      "Para que salgan #{later ? 'a esa hora' : 'ya'}, quita «Solo en horario de atención»."
  end

  def before_start?(time) = @campaign.scheduled_for.present? && time <= @campaign.scheduled_for

  def at(time) = TrackingCampaigns::Zone.say(@campaign.inbox, time)
end
