# frozen_string_literal: true

# Plan-Agenda-Citas — lo que sigue a una cita nueva de un tipo (módulo Agenda avanzada):
#   · confirmación: un día antes (o a la mitad si es antes) se le pide confirmar (Booking::ConfirmJob);
#   · anticipo: si no se marca pagado en `hold_hours`, la cita se cancela sola (Booking::DepositHoldJob).
class Booking::AfterBooking
  def initialize(meeting)
    @meeting = meeting
  end

  def call
    return unless @meeting.appointment_type && @meeting.account.capability?(:booking_pro)

    schedule_confirmation if @meeting.confirmation_status == 'pending'
    schedule_hold if @meeting.deposit_status == 'pending' && @meeting.appointment_type.deposit['hold_hours']
  end

  private

  def schedule_confirmation
    lead = [24.hours, (@meeting.starts_at - Time.current) / 2].min
    Booking::ConfirmJob.set(wait_until: @meeting.starts_at - lead).perform_later(@meeting.id)
  end

  def schedule_hold
    Booking::DepositHoldJob.set(wait: @meeting.appointment_type.deposit['hold_hours'].to_i.hours).perform_later(@meeting.id)
  end
end
