# frozen_string_literal: true

# Plan-Agenda-Citas — la habilidad de citas con un tipo de cita (setting appointment_type_id, de Booking::AgentSettings):
# sus reglas filtran los horarios de Google (Booking::SlotFilter) y la cita lleva su tipo, recurso, anticipo y
# confirmación. Sin tipo no hace nada (el agente queda como siempre). Lo incluye Motor2::Skills::Appointments.
# Cómo le ofrece la cita (2026-12-09; offer y booking_url de Booking::AgentSettings): slots (horarios en el chat), link
# (solo la liga de la página de reservas: sin ver_horarios ni agendar_cita) o both (horarios y la liga). Si el cliente
# ya reservó por la liga, la memoria lo dice para que le confirme y no le ofrezca más.
module Motor2::Skills::AppointmentBooking
  SLOT_TOOLS = %w[ver_horarios agendar_cita].freeze # con «solo la liga» no se ofrecen horarios en el chat

  def tools = link_only? ? all_tools.reject { |t| SLOT_TOOLS.include?(name_of(t)) } : all_tools

  private

  def booking_type
    return @booking_type if defined?(@booking_type)

    id = setting(:appointment_type_id)
    @booking_type = id && AppointmentType.find_by(account_id: config.account.id, id: id)
  end

  def booking_filter(inner)
    booking_type ? Booking::SlotFilter.new(booking_type, inner, services: -> { Array(@chosen).map(&:id) }) : inner
  end

  def link_offer? = %w[link both].include?(setting(:offer).to_s) && setting(:booking_url).present?

  def link_only? = link_offer? && setting(:offer).to_s == 'link'

  # 2026-12-22: la hora se pide una vez; sin hora no hay cita (no se insiste ni se agenda), y el equipo lo sabe.
  NO_TIME = "\n  La hora se pide UNA sola vez. Si no sabe o no quiere dar hora («paso el domingo cuando pueda», «no sé todavía»), " \
            'no insistas ni le ofrezcas recordarle horarios: dile que lo esperan ese día en el horario del negocio, sin agendar ni ' \
            'decir que quedó agendada; si tienes prospecto_calificado, llámalo con eso en el resumen («pasa el domingo, sin hora»).'

  def booking_link_instructions
    return '' unless link_offer?

    url = setting(:booking_url)
    if link_only?
      "\n- LIGA DE RESERVAS: para la cita NO le des horarios: mándale esta liga para que elija día y hora en el calendario: " \
        "#{url} . Si en la memoria dice que ya reservó por la liga, confírmale día y hora y no se la vuelvas a mandar."
    else
      "\n- LIGA DE RESERVAS: además de los horarios de ver_horarios, dale esta liga por si prefiere ver todo el calendario y " \
        "elegir él: #{url} . Si en la memoria dice que ya reservó por la liga, confírmale y no le ofrezcas más horarios."
    end
  end

  # La cita que el cliente ya reservó solo en la página pública (este tipo, de aquí en adelante).
  def link_booked_line
    return nil unless link_offer?

    meeting = Booking::AgentSettings.link_booking(config.skill('appointments'), @turn.conversation&.contact)
    meeting && "YA RESERVÓ POR LA LIGA: #{self.class.label(meeting.starts_at.in_time_zone(zone))} (con #{meeting.organizer&.name})."
  end

  def booking_extras(created)
    return unless booking_type

    created.update_columns(Booking::Engine.new(booking_type).extras(created.starts_at, created.ends_at, source: 'agent')) # rubocop:disable Rails/SkipsModelValidations
    Booking::AfterBooking.new(created).call
  end
end
