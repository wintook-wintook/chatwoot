# Soporte: configuración o código · G4: el investigador comprobó que es del código → caso «Falla nuestra» con el archivo y la línea, para desarrollo.
# Como Support::SystemFault: si ya hay uno abierto de la misma línea, se le suma a quién le pasa. El caso del cliente sigue aparte, con una nota.
#   Support::CodeFault.new(investigation, line: 'app/x.rb:12', cause: '…').report! → CaseTicket
class Support::CodeFault
  META = Support::SystemFault::META

  def initialize(investigation, line:, cause:)
    @investigation = investigation
    @line = line
    @cause = cause
    @case = investigation.case_ticket
  end

  def report!
    fault = portal.with_lock { open_ticket ? join(open_ticket) : create }
    @case.add_internal_note!(content: t(:sent_to, folio: fault.folio || "##{fault.id}"))
    fault
  end

  private

  def key = "code.#{@line}"
  def portal = @portal ||= Support::Escalation.portal

  def open_ticket
    @open_ticket ||= portal.account.case_tickets.where.not(status: CaseTicket::CLOSED_STATUSES)
                           .where("case_tickets.metadata -> '#{META}' ->> 'key' = ?", key).order(:id).last
  end

  def join(ticket)
    return ticket if Support::SystemFault.affected(ticket).any? { |who| who['case_ticket_id'] == @case.id }

    fault = ticket.metadata[META]
    ticket.update!(metadata: ticket.metadata.merge(META => fault.merge('affected' => fault['affected'].to_a + [person])))
    ticket.add_internal_note!(content: t(:also_affects, company: company.name, folio: folio))
    ticket
  end

  def create
    ticket = Support::Escalation.create_case(
      title: "#{I18n.t('support.escalation.fault_prefix')} · #{@cause.squish}".truncate(Support::SystemFault::TITLE_MAX), ticket_kind: 'incident',
      description: t(:description, line: @line, cause: @cause, company: company.name, account: company.id, folio: folio),
      team_id: portal.chat_case['fault_team_id']
    )
    ticket.update!(metadata: ticket.metadata.to_h.merge(META => { 'key' => key, 'affected' => [person] }))
    ticket
  end

  def company = @investigation.account
  def folio = @case.folio || "##{@case.id}"
  def person = { 'account_id' => company.id, 'user_id' => session&.user_id, 'session_id' => session&.id, 'case_ticket_id' => @case.id }
  def session = @session ||= SupportSession.where(case_ticket_id: @case.id, account_id: company.id).order(:id).first
  def t(key, **) = I18n.t("support.investigator.code_fault.#{key}", **)
end
