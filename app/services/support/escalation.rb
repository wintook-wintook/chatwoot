# Agente de soporte · F10 (docs/agente_soporte_plan.md, D6): levantar un caso a soporte con el diagnóstico.
#
# El caso va a Tickets de la cuenta de Kontrolya (la dueña del portal de Dali), con la configuración de casos de ese
# portal (portal.community['case']: solicitante, tipo, prioridad, agente, equipo). Sin solicitante configurado, el
# primer Administrador de esa cuenta. Es interno: el usuario no lo ve; el equipo le escribe por su correo.
#
#   Support::Escalation.new(session).raise!(note:)   el usuario confirmó: uno por revisión (la deja «escalated»)
#   Support::Escalation.new(session).automatic!       capa ④ (falla nuestra): sin preguntar (D6). Si otra empresa ya
#                                                     reportó la misma falla en AUTO_WINDOW, no abre otro: le agrega
#                                                     una nota a ese caso («también le pasa a …»)
#   Support::Escalation.available?                    ¿hay a dónde mandarlo?
class Support::Escalation
  AUTO_WINDOW = 6.hours
  # Solo lo nuestro que sí bloquea al usuario. Los correos del sistema (system.mail.*) no afectan sus bandejas: Dali
  # lo menciona y, si quiere, el usuario pide el caso.
  AUTO_CODES = /\Asystem\.(queue|server_error|ai|assignment\.queue_out_of_sync)/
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

  def initialize(session)
    @session = session
  end

  def raise!(note: nil)
    raise ArgumentError, 'No hay a dónde levantar el caso (Tickets de Kontrolya).' unless self.class.available?
    return @session.case_ticket if @session.case_ticket

    @session.with_lock do
      ticket = in_portal_locale { create_ticket(note: note) }
      @session.escalate!(ticket)
      ticket
    end
  end

  # Fallas nuestras de esta revisión (system.* en falla). nil si no hay o no hay a dónde mandarlo.
  def automatic!
    return unless self.class.available? && @session.open?

    codes = ours_codes(@session)
    return if codes.empty?

    same = recent_with(codes)
    return raise!(note: in_portal_locale { I18n.t('support.escalation.automatic') }) unless same

    note = in_portal_locale { I18n.t('support.escalation.also_affects', company: @session.account.name, user: @session.user&.name.to_s) }
    same.case_ticket.add_internal_note!(content: note)
    @session.escalate!(same.case_ticket)
    same.case_ticket
  end

  private

  def ours_codes(session) = session.problem_findings.select { |f| f['status'] == 'fail' && f['code'].match?(AUTO_CODES) }.pluck('code').uniq

  def recent_with(codes)
    SupportSession.where(status: 'escalated', closed_at: AUTO_WINDOW.ago..).where.not(case_ticket_id: nil).where.not(id: @session.id)
                  .order(closed_at: :desc).limit(50).find { |other| ours_codes(other).intersect?(codes) }
  end

  def portal = @portal ||= self.class.portal

  def in_portal_locale(&) = self.class.in_portal_locale(&)

  def settings = portal.chat_case.to_h
  def account = portal.account

  def create_ticket(note:)
    Cases::OrchestratorService.new(account: account).create_internal(
      requester: requester, title: title, description: description(note), case_type_id: settings['case_type_id'],
      priority: settings['priority'].presence || 'medium', assignee: pick(account.users, settings['assignee_id']),
      team: pick(account.teams, settings['team_id'])
    )
  end

  def pick(scope, id) = id.present? ? scope.find_by(id: id) : nil

  def requester
    pick(account.users, settings['requester_id']) ||
      account.account_users.where(role: :administrator).order(:id).first&.user ||
      raise(ArgumentError, 'La cuenta de Kontrolya no tiene a quién poner como solicitante.')
  end

  def title
    "#{I18n.t('support.escalation.title_prefix')} · #{@session.account.name} · «#{@session.problem.to_s.squish.truncate(TITLE_MAX)}»"
  end

  def description(note)
    t = ->(key) { I18n.t("support.escalation.#{key}") }
    [
      "**#{t.call(:problem)}**\n#{@session.problem}",
      "**#{t.call(:who)}**\n#{who}",
      "**#{t.call(:checks)}**\n#{checks_text}",
      "**#{t.call(:findings)}**\n#{findings_text}",
      note.present? && "**#{t.call(:note)}**\n#{note}",
      "**#{t.call(:session)}**\n##{@session.id} · #{@session.source}"
    ].compact_blank.join("\n\n")
  end

  def who
    user = @session.user
    role = user && @session.account.account_users.find_by(user: user)&.role
    ["#{@session.account.name} (cuenta ##{@session.account_id})", user && "#{user.name} · #{user.email}", role].compact.join(' · ')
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
