# Dali investiga en la plática · I4: lo que se investigó en la plática va como nota interna del caso, una sola vez, se levante como se levante (Dali,
# el botón «Sí, pásala» o el modelo) y aunque termine después.
#   CaseNote.attach(session, ticket)   se levantó el caso de esa revisión
#   CaseNote.add(investigation)        terminó: si ya tenía caso, se le agrega
module Support::Investigator::CaseNote
  module_function

  def attach(session, ticket)
    investigation = session && SupportInvestigation.where(support_session_id: session.id).order(:id).last
    return unless investigation

    investigation.update!(case_ticket: ticket) if investigation.case_ticket_id.nil?
    add(investigation)
  end

  def add(investigation)
    investigation.with_lock do
      result = investigation.result.to_h
      next if investigation.running? || investigation.case_ticket.nil? || result['anotada']

      text = result['nota'].presence || I18n.t('support.investigator.reply.unfinished')
      investigation.case_ticket.add_internal_note!(content: text)
      investigation.update!(result: result.merge('anotada' => true))
    end
  end
end
