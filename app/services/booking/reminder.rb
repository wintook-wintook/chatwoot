# frozen_string_literal: true

# Plan-Agenda-Citas — el recordatorio de una cita con tipo (2026-12-15). La casilla «Recordatorio [24] h antes» del tipo
# se guardaba y nadie la usaba; y con Agenda avanzada el agente apagaba el suyo creyendo que lo mandaba el tipo: al
# cliente no le llegaba ninguno. Ahora el TIPO decide si y cuándo (para cualquier cita de ese tipo); el texto:
#   · agendada por un agente o una campaña → el suyo (Motor2::AppointmentNotice: «Antes de su cita», su plantilla);
#   · por la página de reservas, Dali o la Agenda → Booking::ReminderJob (booking.reminder).
# Si el tipo además pide confirmar (Agenda avanzada), sale solo la confirmación (Booking::ConfirmJob), que ya recuerda.
module Booking::Reminder
  SHORT_BEFORE = 2.hours

  module_function

  # Cuándo sale, o nil (sin tipo, el tipo no lo tiene, ya se le pide confirmar o ya no da tiempo).
  def at(meeting)
    type = meeting.appointment_type
    return nil unless type && on?(type) && meeting.confirmation_status != 'pending'

    time = meeting.starts_at - hours(type).hours
    time = meeting.starts_at - SHORT_BEFORE if time < 1.hour.from_now
    time.future? ? time : nil
  end

  def on?(type) = type.reminder.to_h['on'] != false

  def hours(type) = (type.reminder.to_h['hours_before'].presence || 24).to_i

  # «24 h antes» para las pantallas y Dali.
  def text(type) = on?(type) ? "#{hours(type)} h antes" : nil
end
