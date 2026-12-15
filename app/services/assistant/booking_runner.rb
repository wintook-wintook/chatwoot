# frozen_string_literal: true

# Asistente (Dali) — Plan-Agenda-Citas: agenda la cita confirmada con su tipo (Booking::Engine, origen «dali»). Se
# incluye en Assistant::Executor.
module Assistant::BookingRunner
  def run_booking(payload)
    agenda_writable!
    type = AppointmentType.active.find_by!(account_id: @account.id, id: payload['appointment_type_id'])
    contact = @account.contacts.find(payload['contact_id'])
    meeting = Booking::Engine.new(type).book(starts_at: Time.zone.parse(payload['starts_at'].to_s), contact: contact,
                                             user_id: payload['user_id'], notes: payload['notes'], source: 'dali')
    link = Booking::VideoLink.url(meeting.reload)
    done("Cita agendada: #{type.name} con #{meeting.organizer&.name}#{" · videollamada: #{link}" if link}", "#{base}/tickets/tasks")
  rescue Booking::Engine::Unavailable => e
    raise Assistant::Executor::Refused, e.message
  end
end
