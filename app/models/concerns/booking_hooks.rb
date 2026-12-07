# frozen_string_literal: true

# Plan-Agenda-Citas — la cita y su tipo: cuando se cancela se le ofrece el horario a la lista de espera (Agenda
# avanzada); cuando falta se le ofrece otra fecha (si el tipo lo pide); cuando se marca como hecha salen las encuestas
# «después de la cita» (módulo Encuestas).
module BookingHooks
  extend ActiveSupport::Concern

  included do
    belongs_to :appointment_type, optional: true
    belongs_to :booking_resource, optional: true

    after_update :remember_booking_status, if: :appointment_type_id?
    after_commit :booking_status_changed, on: :update, if: :appointment_type_id?
  end

  private

  def remember_booking_status
    @booking_status_change = status if saved_change_to_status?
  end

  def booking_status_changed
    change = @booking_status_change
    @booking_status_change = nil
    Booking::StatusJob.perform_later(id, change) if change.in?(%w[cancelled no_show held])
  end
end
