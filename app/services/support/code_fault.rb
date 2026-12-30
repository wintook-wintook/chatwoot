# Soporte: configuración o código · G4: el investigador comprobó que es del código → caso «Falla nuestra» con el archivo y la línea, para desarrollo.
# Como Support::SystemFault: si ya hay uno abierto de la misma falla (Support::KnownFault), se le suma a quién le pasa.
# El caso del cliente sigue aparte, con una nota. Si salió de una plática (I3) no hay caso del cliente: se anota la revisión.
# Si el investigado ya es un caso «Falla nuestra», no se abre otro: se le anota la línea.
#   Support::CodeFault.new(investigation, line: 'app/x.rb:12', cause: '…', error: SupportInternalError).report! → CaseTicket
# error: el error guardado que lo prueba, si hay; de ahí sale la firma. Sin él solo se reconoce por la línea exacta.
class Support::CodeFault
  META = Support::SystemFault::META

  def initialize(investigation, line:, cause:, error: nil)
    @investigation = investigation
    @line = line
    @cause = cause
    @signature = Support::FaultSignature.of(error)
    @case = investigation.case_ticket
  end

  def report!
    fault = portal.with_lock { known ? join(known) : (mark_own || create) }
    return fault if @case.nil? || fault == @case

    @case.add_internal_note!(content: t(:sent_to, folio: fault.folio || "##{fault.id}"))
    fault
  end

  private

  def key = "#{Support::KnownFault::CODE}#{@line}"
  def signed(fault) = Support::KnownFault.signed(fault, @signature)
  def portal = @portal ||= Support::Escalation.portal

  # El caso de esa falla: abierto, o corregido hace poco (se reabre si volvió a salir). Sin firma no se sabe si volvió: va en otro.
  def known
    return @known if defined?(@known)

    fault = Support::KnownFault.find(key: key, signature: @signature)
    return @known = fault&.ticket unless fault&.fixed?
    return @known = Support::KnownFault.open_ticket(key: key) if @signature.nil?

    back = Support::FaultReturn.seen?(fault, key: nil, signature: @signature, account_id: company.id)
    Support::FaultReturn.reopen!(fault.ticket, I18n.t('support.escalation.returned', company: company.name)) if back
    @known = fault.ticket
  end

  def mark_own
    fault = @case&.metadata.to_h[META] or return

    @case.update!(metadata: @case.metadata.merge(META => signed(fault.merge('code_key' => key))))
    @case.add_internal_note!(content: t(:found_line, line: @line))
    @case
  end

  def join(ticket)
    return ticket if ticket == @case || Support::SystemFault.affected(ticket).any? { |who| same?(who) }

    fault = ticket.metadata[META]
    ticket.update!(metadata: ticket.metadata.merge(META => signed(fault.merge('affected' => fault['affected'].to_a + [person]))))
    ticket.add_internal_note!(content: t(:also_affects, company: company.name, origin: origin))
    ticket
  end

  def create
    ticket = Support::Escalation.create_case(
      title: "#{I18n.t('support.escalation.fault_prefix')} · #{@cause.squish}".truncate(Support::SystemFault::TITLE_MAX), ticket_kind: 'incident',
      description: t(:description, line: @line, cause: @cause, company: company.name, account: company.id, origin: origin),
      team_id: portal.chat_case['fault_team_id']
    )
    ticket.update!(metadata: ticket.metadata.to_h.merge(META => signed({ 'key' => key, 'affected' => [person] })))
    ticket
  end

  def company = @investigation.account
  def origin = @case ? t(:from_case, folio: @case.folio || "##{@case.id}") : t(:from_chat, session: session.id)

  # Sin caso, es la misma persona en la misma empresa.
  def same?(who)
    @case ? who['case_ticket_id'] == @case.id : who.values_at('account_id', 'user_id') == [company.id, session.user_id]
  end

  def person = { 'account_id' => company.id, 'user_id' => session&.user_id, 'session_id' => session&.id, 'case_ticket_id' => @case&.id }.compact
  def session = @investigation.reported
  def t(key, **) = I18n.t("support.investigator.code_fault.#{key}", **)
end
