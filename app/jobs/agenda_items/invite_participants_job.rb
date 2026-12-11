# frozen_string_literal: true

# Agenda (2026-12-07) — tras ligar un evento de Google como tarea agendada, invita en Google a sus
# participantes (AgendaItems::GoogleInviteService). Con la conexión de quien la ligó (la misma con
# la que se leyó el evento). Si falla, la tarea agendada sigue igual: solo no llegó a su Google.
class AgendaItems::InviteParticipantsJob < ApplicationJob
  queue_as :low

  def perform(meeting_id, user_id)
    meeting = CaseMeeting.find_by(id: meeting_id)
    return if meeting.nil? || meeting.google_event_id.blank?

    emails = Cases::Meetings::GoogleMirrorService.new(meeting).participant_emails
    return if emails.empty?

    integration = UserCalendarIntegration.find_by(account_id: meeting.account_id, user_id: user_id)
    return if integration.nil?

    calendar_id = meeting.google_calendar_id.presence || 'primary'
    AgendaItems::GoogleInviteService.new(integration).add_attendees(meeting.google_event_id, emails, calendar_id: calendar_id)
    AgendaItems::CoworkerCache.clear(meeting)
  rescue StandardError => e
    Rails.logger.error("[Agenda] InviteParticipantsJob #{meeting_id}: #{e.message}")
  end
end
