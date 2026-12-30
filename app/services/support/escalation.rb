# Agente de soporte · F10 (docs/agente_soporte_plan.md, D6): levantar un caso a soporte con el diagnóstico.
#
# El caso va a Tickets de la cuenta de Kontrolya (la dueña del portal de Dali), con la configuración de casos de ese
# portal (portal.community['case']: solicitante, tipo, prioridad, agente, equipo). Sin solicitante configurado, el
# primer Administrador de esa cuenta. Es interno: el usuario no lo ve; el equipo le escribe por su correo.
#
#   Support::Escalation.new(session).raise!(note:)   el usuario confirmó: uno por revisión (la deja «escalated»)
#   Support::Escalation.new(session).automatic!       capa ④ (falla nuestra): sin preguntar (D6). Va en su propio caso
#                                                     (Support::SystemFault); la revisión sigue abierta con lo que preguntó
#                                                     el cliente, salvo que la falla sea justo su problema
#   Support::Escalation.create_case(title:, description:, …)  en Tickets de Kontrolya, siempre con quién lo vea
#   Support::Escalation.available?                    ¿hay a dónde mandarlo?
class Support::Escalation
  TITLE_MAX = 120
  FINDINGS_MAX = 15

  def self.portal = Portal.find_by(slug: Assistant::GuidePublisher.portal_slug)

  def self.available? = portal&.tickets_available? || false

  # Lo que lee el equipo de Kontrolya va en el idioma del portal de Dali (F11). Sin idioma configurado, español
  # (Portal#default_locale caería en inglés).
  def self.in_portal_locale(&)
    return I18n.with_locale(:es, &) if portal.config.to_h['default_locale'].blank?

    PortalCommunity::ChatCase.in_locale(portal, &)
  end

  # team_id: el de las fallas nuestras; sin él, el equipo y el agente de los casos del portal.
  def self.create_case(title:, description:, ticket_kind: nil, team_id: nil)
    settings = portal.chat_case
    account = portal.account
    asker = requester(account, settings)
    ticket = Cases::OrchestratorService.new(account: account).create_internal(
      requester: asker, title: title, description: description, case_type_id: settings['case_type_id'], ticket_kind: ticket_kind,
      priority: settings['priority'].presence || 'medium', team: account.teams.find_by(id: team_id || settings['team_id']),
      assignee: (account.users.find_by(id: settings['assignee_id']) unless team_id)
    )
    Support::CaseOwner.ensure!(ticket, asker)
  end

  def self.requester(account, settings)
    account.users.find_by(id: settings['requester_id']) ||
      account.account_users.where(role: :administrator).order(:id).first&.user ||
      raise(ArgumentError, 'La cuenta de Kontrolya no tiene a quién poner como solicitante.')
  end

  def self.who(session)
    user = session.user
    role = user && session.account.account_users.find_by(user: user)&.role
    ["#{session.account.name} (cuenta ##{session.account_id})", user && "#{user.name} · #{user.email}", role].compact.join(' · ')
  end

  def initialize(session)
    @session = session
    @fault_outcomes = []
  end

  # Después de automatic!: qué pasó con cada falla nuestra (Support::SystemFault::Outcome), para contárselo a la persona.
  attr_reader :fault_outcomes

  def raise!(note: nil)
    raise ArgumentError, 'No hay a dónde levantar el caso (Tickets de Kontrolya).' unless self.class.available?
    return @session.case_ticket if @session.case_ticket

    ticket = @session.with_lock do
      in_portal_locale { create_ticket(note: note) }.tap { |created| @session.escalate!(created) }
    end
    in_portal_locale { Support::Investigator::CaseNote.attach(@session, ticket) }
    Support::AutoInvestigation.start(@session)
    ticket
  end

  # Fallas nuestras de esta revisión (system.* en falla). nil si no hay o no hay a dónde mandarlo.
  def automatic!
    return unless self.class.available? && @session.open?

    fault = Support::SystemFault.new(@session)
    return unless fault.any?

    explains = fault.explains? # antes de reportarla: después ya es conocida
    tickets = in_portal_locale { fault.report! }
    @fault_outcomes = fault.outcomes
    @session.escalate!(tickets.first) if explains && tickets.any?
    investigate(tickets)
    tickets.first
  end

  private

  def investigate(faults)
    faults.each { |ticket| Support::AutoInvestigation.start(@session, ticket: ticket) if Support::SystemFault.server_error?(ticket) }
  end

  def in_portal_locale(&) = self.class.in_portal_locale(&)

  def create_ticket(note:) = self.class.create_case(title: title, description: description(note))

  def title
    "#{I18n.t('support.escalation.title_prefix')} · #{@session.account.name} · «#{@session.problem.to_s.squish.truncate(TITLE_MAX)}»"
  end

  def description(note)
    t = ->(key) { I18n.t("support.escalation.#{key}") }
    [
      "**#{t.call(:problem)}**\n#{@session.problem}",
      "**#{t.call(:who)}**\n#{self.class.who(@session)}",
      "**#{t.call(:checks)}**\n#{checks_text}",
      "**#{t.call(:findings)}**\n#{findings_text}",
      note.present? && "**#{t.call(:note)}**\n#{note}",
      "**#{t.call(:session)}**\n##{@session.id} · #{@session.source}"
    ].compact_blank.join("\n\n")
  end

  def checks_text
    @session.checks.map { |check| "- #{check['check']} · #{check['target']} · #{check['status']}" }.join("\n").presence || '—'
  end

  def findings_text
    @session.problem_findings.first(FINDINGS_MAX).map do |finding|
      ["- [#{finding['status']}] #{finding['title']}", finding['detail'], "(#{finding['code']})"].compact_blank.join(' · ')
    end.join("\n").presence || I18n.t('support.escalation.no_findings')
  end
end
