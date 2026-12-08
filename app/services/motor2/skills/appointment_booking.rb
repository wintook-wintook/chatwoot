# frozen_string_literal: true

# Plan-Agenda-Citas — la habilidad de citas con un tipo de cita (setting appointment_type_id, de Booking::AgentSettings):
# sus reglas filtran los horarios de Google (Booking::SlotFilter) y la cita lleva su tipo, recurso, anticipo y
# confirmación. Sin tipo no hace nada (el agente queda como siempre). Lo incluye Motor2::Skills::Appointments.
module Motor2::Skills::AppointmentBooking
  private

  def booking_type
    return @booking_type if defined?(@booking_type)

    id = setting(:appointment_type_id)
    @booking_type = id && AppointmentType.find_by(account_id: config.account.id, id: id)
  end

  def booking_filter(inner)
    booking_type ? Booking::SlotFilter.new(booking_type, inner, services: -> { Array(@chosen).map(&:id) }) : inner
  end

  def booking_extras(created)
    return unless booking_type

    created.update_columns(Booking::Engine.new(booking_type).extras(created.starts_at, created.ends_at, source: 'agent')) # rubocop:disable Rails/SkipsModelValidations
    Booking::AfterBooking.new(created).call
  end
end
