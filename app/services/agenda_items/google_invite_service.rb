# frozen_string_literal: true

# Agenda (2026-12-07) — un evento de Google ligado como tarea agendada (p. ej. el que dejó Calendly):
# sus participantes del equipo se agregan como invitados en Google. Solo se tocan los invitados: el
# título y la descripción (los de Calendly) se quedan como están, y los invitados que ya tenía se
# conservan con su respuesta. Sin correo de aviso (sendUpdates none): al cliente no le llega una
# «invitación actualizada»; a los del equipo les avisa Kontrolya y el evento aparece en su calendario.
class AgendaItems::GoogleInviteService < GoogleCalendarService
  # → true si agregó a alguien, false si no hacía falta.
  def add_attendees(event_id, emails, calendar_id: 'primary')
    event = get_event(event_id, calendar_id: calendar_id)
    return false if event == :already_gone

    current = Array(event['attendees'])
    taken = current.to_set { |a| a['email'].to_s.downcase }
    missing = emails.map { |e| e.to_s.downcase }.compact_blank.uniq.reject { |e| taken.include?(e) }
    return false if missing.empty?

    patch("/calendars/#{CGI.escape(calendar_id)}/events/#{CGI.escape(event_id)}",
          { attendees: current + missing.map { |email| { email: email } } }, query: { sendUpdates: 'none' })
    true
  end
end
