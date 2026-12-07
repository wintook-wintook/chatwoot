# frozen_string_literal: true

# Plan-Agenda-Citas (módulo Agenda avanzada) — lista de espera: el cliente quería un horario que no había; cuando se
# libera uno (se cancela una cita de ese tipo) se le ofrece (Booking::Waitlist).
class BookingWaitlistEntry < ApplicationRecord
  belongs_to :account
  belongs_to :appointment_type
  belongs_to :contact
  belongs_to :user, optional: true

  enum status: { waiting: 0, offered: 1, booked: 2, expired: 3 }
end
