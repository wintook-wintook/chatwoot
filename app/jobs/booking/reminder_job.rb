# frozen_string_literal: true

# Plan-Agenda-Citas — el recordatorio de una cita con tipo que NO agendó un agente ni una campaña (página de reservas,
# Dali, la Agenda): por su conversación (WhatsApp con la ventana abierta) o por correo (Booking::Notify). Booking::Reminder.
class Booking::ReminderJob < ApplicationJob
  queue_as :low

  def perform(meeting_id, stamp)
    meeting = CaseMeeting.find_by(id: meeting_id)
    return unless meeting
    return unless meeting.contact && (meeting.scheduled? || meeting.rescheduled?) && meeting.starts_at.iso8601 == stamp

    text = I18n.t('booking.reminder', name: meeting.contact.name.to_s.split.first.to_s, type: meeting.appointment_type&.name,
                                      when: Booking::Format.when(meeting), company: meeting.account.name)
    Booking::Notify.new(meeting).deliver(Booking::VideoLink.with_line(text, meeting)) # videollamada: con su liga
  end
end
