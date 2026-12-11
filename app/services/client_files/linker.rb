# frozen_string_literal: true

# Expediente del cliente — el caso de una conversación: el abierto más reciente que la tiene (como principal o como
# conversación adicional) o, si todos están cerrados, el más reciente. Cuando una conversación se liga a un caso
# después, sus archivos que no tenían caso pasan a ese caso.
module ClientFiles::Linker
  module_function

  def case_for(conversation)
    extra = CaseTicketConversation.where(conversation_id: conversation.id).select(:case_ticket_id)
    scope = CaseTicket.where(account_id: conversation.account_id)
    tickets = scope.where(conversation_id: conversation.id).or(scope.where(id: extra))
    tickets.where.not(status: CaseTicket::CLOSED_STATUSES).order(updated_at: :desc).first || tickets.order(updated_at: :desc).first
  end

  def link(ticket, conversation_id)
    return if ticket.nil? || conversation_id.blank?

    ClientFile.where(account_id: ticket.account_id, conversation_id: conversation_id, case_ticket_id: nil)
              .update_all(case_ticket_id: ticket.id, updated_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
  end
end
