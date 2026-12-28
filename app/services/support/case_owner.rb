# Dali por niveles · F0 (docs/soporte_niveles_ia_plan.md): ningún caso de soporte se queda sin quién lo vea. Si ni la
# configuración del portal ni las reglas de Tickets le pusieron agente o un equipo con gente, se le asigna a `fallback`
# (el solicitante configurado) y se dice en una nota.
module Support::CaseOwner
  module_function

  def ensure!(ticket, fallback)
    return ticket if owned?(ticket) || fallback.nil?

    ticket.update!(assignee: fallback, assignee_type: :agent)
    ticket.add_internal_note!(content: I18n.t('support.escalation.no_owner', name: fallback.name))
    ticket
  end

  def owned?(ticket) = ticket.assignee_id.present? || ticket.team&.team_members&.exists? || false
end
