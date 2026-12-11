# frozen_string_literal: true

# Plan-Agenda-Citas (Agenda avanzada) — lista de espera de un tipo de cita: cuando se libera un horario (se cancela una
# cita) se le ofrece al primero que espera en esas fechas, con la liga de reservas.
class Booking::Waitlist
  def initialize(type)
    @type = type
  end

  def add(contact, from_date: nil, to_date: nil, user_id: nil, note: nil)
    BookingWaitlistEntry.create!(account: @type.account, appointment_type: @type, contact: contact, from_date: from_date,
                                 to_date: to_date, user_id: user_id, note: note.to_s.first(200).presence)
  end

  def offer(meeting)
    return unless @type.account.capability?(:booking_pro)

    entry = candidates(meeting.starts_at.to_date).first
    return unless entry

    Booking::Notify.new(meeting.dup.tap { |m| m.contact = entry.contact }).deliver(
      I18n.t('booking.waitlist', name: entry.contact.name.to_s.split.first.to_s, type: @type.name,
                                 when: Booking::Format.when(meeting), url: Booking::Format.public_url(@type))
    )
    entry.update!(status: :offered, offered_at: Time.current)
  end

  private

  def candidates(date)
    BookingWaitlistEntry.waiting.where(appointment_type_id: @type.id).order(:created_at)
                        .where('from_date IS NULL OR from_date <= ?', date).where('to_date IS NULL OR to_date >= ?', date)
  end
end
