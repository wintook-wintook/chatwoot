# Agente de soporte · F12 (docs/agente_soporte_plan.md §7 «Casos pasados»): un caso de soporte que se resuelve o se
# cierra con lo que hizo soporte alimenta la memoria de soluciones, POR REVISAR (lo aprueba Kontrolya en «Soluciones»).
#
# La solución es el motivo del cierre o, si no lo escribió, la última nota interna de una persona (las del sistema, como
# «También le pasa a …», no cuentan). Una sola vez por revisión: la nota queda en su `resolution`.
class Support::LearnFromCaseJob < ApplicationJob
  queue_as :low
  CLOSED = %w[resolved closed].freeze

  def perform(case_ticket_id)
    ticket = CaseTicket.find_by(id: case_ticket_id)
    return unless ticket && (ticket.resolved? || ticket.closed?)

    session = SupportSession.where(case_ticket_id: ticket.id, resolution: nil).order(:id).first
    note = session && solution_note(ticket)
    return if note.blank?

    solution = Support::Solutions.learn_written!(session, note)
    SupportSession.where(case_ticket_id: ticket.id, resolution: nil)
                  .update_all(resolution: note.truncate(SupportSession::NOTE_MAX), solution_id: solution&.id) # rubocop:disable Rails/SkipsModelValidations
  end

  private

  def solution_note(ticket)
    events = ticket.case_events.order(created_at: :desc)
    closing = events.find { |event| CLOSED.include?(event.payload.to_h['to']) }
    closing&.payload.to_h['reason'].presence ||
      events.where(event_type: :internal_note, origin: :agent).first&.payload.to_h['content'].presence
  end
end
