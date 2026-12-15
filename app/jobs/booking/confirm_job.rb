# frozen_string_literal: true

# Plan-Agenda-Citas (Agenda avanzada) — le pide al cliente que confirme su cita (WhatsApp con la ventana abierta o correo).
# Si contesta, la persona la marca en la Agenda (o el agente con «mover/cancelar»).
class Booking::ConfirmJob < ApplicationJob
  queue_as :low

  def perform(meeting_id)
    meeting = CaseMeeting.find_by(id: meeting_id)
    return unless meeting&.scheduled? && meeting.confirmation_status == 'pending' && meeting&.contact

    text = I18n.t('booking.confirm', name: meeting.contact.name.to_s.split.first.to_s, type: meeting.appointment_type&.name,
                                     when: Booking::Format.when(meeting), company: meeting.account.name)
    Booking::Notify.new(meeting).deliver(Booking::VideoLink.with_line(text, meeting)) # videollamada: con su liga
    meeting.update_columns(confirmation_requested_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
  end
end
