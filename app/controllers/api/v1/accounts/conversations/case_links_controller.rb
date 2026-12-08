# frozen_string_literal: true

# Los casos a los que está ligada una conversación (como principal o adicional), para el panel de la conversación:
# «Mover a otro caso» (POST case_tickets/:id/conversations/:display_id/move) y «Desligar del caso»
# (DELETE case_tickets/:id/conversations/:display_id; si era la principal sube la adicional más antigua).
# Solo los casos que quien pregunta puede ver.
#
#   GET /api/v1/accounts/:account_id/conversations/:conversation_id/case_links
#   → { cases: [{ id, folio, title, status, primary, editable, has_contact }] }
class Api::V1::Accounts::Conversations::CaseLinksController < Api::V1::Accounts::Conversations::BaseController
  def index
    render json: { cases: linked_cases.map { |ticket| case_json(ticket) } }
  end

  private

  def linked_cases
    extra_ids = CaseTicketConversation.where(conversation_id: @conversation.id).select(:case_ticket_id)
    account_case_tickets.where('case_tickets.conversation_id = :id OR case_tickets.id IN (:extra)', id: @conversation.id, extra: extra_ids)
                        .order(updated_at: :desc).limit(20)
  end

  def case_json(ticket)
    { id: ticket.id, folio: ticket.folio, title: ticket.title, status: ticket.status,
      primary: ticket.conversation_id == @conversation.id, editable: !ticket.frozen_for_edit?,
      has_contact: ticket.contact_id.present? }
  end
end
