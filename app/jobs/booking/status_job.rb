# frozen_string_literal: true

# Plan-Agenda-Citas — después de que una cita de un tipo cambia:
#   cancelled → el horario se le ofrece a la lista de espera (Agenda avanzada)
#   no_show   → se le ofrece otra fecha con la liga de reservas (si el tipo lo pide; Agenda avanzada)
#   held      → las encuestas «después de la cita» (módulo Encuestas)
class Booking::StatusJob < ApplicationJob
  queue_as :low

  def perform(meeting_id, status)
    meeting = CaseMeeting.find_by(id: meeting_id)
    return unless meeting&.appointment_type

    case status
    when 'cancelled' then Booking::Waitlist.new(meeting.appointment_type).offer(meeting)
    when 'no_show' then offer_new_date(meeting)
    when 'held' then Surveys::Triggers.fire(:appointment_held, meeting)
    end
  end

  private

  def offer_new_date(meeting)
    type = meeting.appointment_type
    return unless meeting.account.capability?(:booking_pro) && type.rule(:no_show_offer) && meeting.contact

    meeting.update_columns(no_show_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
    Booking::Notify.new(meeting).deliver(I18n.t('booking.no_show', name: meeting.contact.name.to_s.split.first.to_s, type: type.name,
                                                                   url: Booking::Format.public_url(type)))
  end
end
