# frozen_string_literal: true

# Plan-Agenda-Citas (Agenda avanzada) — el anticipo no se marcó pagado a tiempo: la cita se cancela y se le avisa.
class Booking::DepositHoldJob < ApplicationJob
  queue_as :low

  def perform(meeting_id)
    meeting = CaseMeeting.find_by(id: meeting_id)
    return unless meeting&.scheduled? && meeting.deposit_status == 'pending'

    meeting.update!(status: :cancelled, cancelled_at: Time.current)
    Cases::MeetingSyncJob.perform_later(meeting.id, 'cancel') if meeting.google_event_id.present?
    Booking::Notify.new(meeting).deliver(I18n.t('booking.deposit_expired', type: meeting.appointment_type&.name, when: Booking::Format.when(meeting)))
  end
end
