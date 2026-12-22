# frozen_string_literal: true

# Asistente (Dali) — agente de soporte (docs/agente_soporte_plan.md F8): «algo no me funciona».
# Se llaman como las de navegación (Assistant::Tools#call: public_send) y devuelven { result:, suggestions: }.
#   support_check       corre las revisiones (Support::Checks::*) que pide el modelo, las guarda en una sesión de soporte
#                       (SupportSession) y trae lo que a otras empresas les funcionó con lo mismo (Support::Solutions)
#   support_try_record  prueba a guardar un contacto u organización sin guardarlo (Support::Checks::TryRecord)
#   support_close       cómo terminó: funcionó (aprende la solución), la solución sugerida no sirvió, o lo dejó
# Todo con los permisos de quien pregunta (cada revisión los aplica). Se incluye en Assistant::Tools.
module Assistant::SupportTools
  SUPPORT_TOOLS = %w[support_check support_try_record support_close].freeze
  SUPPORT_CHECKS = %w[channel message ai_agent campaign permission screen system].freeze
  SUPPORT_MAX_FINDINGS = 14
  SUPPORT_MAX_SUGGESTIONS = 3

  # «Algo no funciona» (no llega, no sale, no contesta, no me deja, me salió un error): es soporte, no una pregunta de uso
  # (Assistant::GuideTools.how_to? no obliga a buscar guías: Dali revisa con support_check).
  PROBLEM = /
    \bno\s+(?:me\s+|le\s+|les\s+|se\s+|nos\s+)?(?:llega\p{L}*|lleg[oó]|sal(?:e|en|i[oó]|ieron)|env[ií]\p{L}*|recib\p{L}*|
      contest\p{L}*|respond\p{L}*|funcion\p{L}*|jala\p{L}*|sirve\p{L}*|deja\p{L}*|guard\p{L}*|aparec\p{L}*|carga\p{L}*|veo|puedo)\b |
    \b(?:sali[oó]\s+(?:un\s+)?error|marca\s+error|da\s+error|fall[aóo]\p{L}*|se\s+cay[oó]|est[aá]\s+ca[ií]d\p{L}*)
  /xi

  def self.problem?(text) = PROBLEM.match?(text.to_s)

  def support_check(args)
    checks = Array(args['checks']).map(&:to_s) & SUPPORT_CHECKS
    return { result: { error: "Di qué revisar: #{SUPPORT_CHECKS.join(', ')}." } } if checks.empty?

    session = support_session(args)
    reports = checks.map { |check| support_run(check, args) }
    reports.grep(Support::Report).each { |report| session.record!(report) }
    { result: { session_id: session.id, reports: reports.map { |report| support_brief(report) },
                past_solutions: session.suggestions.map { |solution| support_solution_brief(solution) } },
      suggestions: support_suggestions(reports) }
  end

  def support_try_record(args)
    session = support_session(args)
    report = Support::Checks::TryRecord.new(account: @account, user: @user, grant: @grant)
                                       .call(kind: args['kind'].to_s, attrs: args['fields'].to_h, id: args['id'].presence)
    session.record!(report)
    { result: { session_id: session.id, report: support_brief(report) } }
  end

  # outcome: worked (finding_code o solution_id de lo que siguió) · not_worked (solution_id sugerida que no sirvió) · gave_up
  def support_close(args)
    session = support_sessions.find_by(id: args['session_id']) || raise(ArgumentError, 'No encontré esa revisión.')
    solution = session.suggested_solution_ids.include?(args['solution_id'].to_i) ? SupportSolution.find_by(id: args['solution_id']) : nil
    case args['outcome']
    when 'worked' then support_worked(session, solution, args)
    when 'not_worked'
      raise ArgumentError, 'Di cuál solución sugerida no sirvió (solution_id).' unless solution

      session.solution_failed!(solution)
    when 'gave_up' then session.unresolved!(args['note'])
    else raise ArgumentError, 'outcome: worked, not_worked o gave_up.'
    end
    { result: { ok: true, status: session.reload.status } }
  end

  private

  def support_sessions = SupportSession.where(account_id: @account.id, user_id: @user.id)

  # La del mismo problema (session_id) o una nueva con lo que escribió.
  def support_session(args)
    found = args['session_id'].present? && support_sessions.open_sessions.find_by(id: args['session_id'])
    found || SupportSession.open!(account: @account, user: @user, source: 'panel',
                                  problem: args['problem'].presence || turn.to_h[:question].to_s)
  end

  def support_worked(session, solution, args)
    code = args['finding_code'].to_s
    code = nil unless session.problem_codes.include?(code)
    session.resolve!(solution: solution, finding_code: (code unless solution), note: (args['note'] unless solution || code))
  end

  # Una revisión que se niega (sin permiso, no existe, no está en esa bandeja) no tumba a las demás.
  def support_run(check, args)
    send("support_run_#{check}", args)
  rescue ArgumentError, ActiveRecord::RecordNotFound => e
    { 'check' => check, 'error' => e.message }
  end

  def support_run_channel(args) = support_check_of(Support::Checks::Channels).call(inbox_id: support_inbox(args), days: support_days(args))

  def support_run_message(args)
    support_check_of(Support::Checks::Messages).call(days: support_days(args), inbox_id: support_inbox(args),
                                                     contact_id: args['contact_id'], conversation_id: args['conversation'])
  end

  def support_run_ai_agent(args)
    support_check_of(Support::Checks::AiAgent).call(conversation_id: args['conversation'], inbox_id: support_inbox(args))
  end

  def support_run_campaign(args) = support_campaign(args['campaign'])

  def support_run_permission(args)
    Support::Checks::Permissions.new(account: @account, user: @user, grant: @grant)
                                .call(area: args['area'], action: args['action'], inbox_id: support_inbox(args), module_key: args['module'])
  end

  def support_run_screen(args) = Support::Checks::ScreenErrors.new(account: @account, user: @user, zone: @zone).call(days: support_days(args))
  def support_run_system(args) = support_check_of(Support::Checks::System).call(inbox_id: support_inbox(args))
  def support_days(args) = (args['days'].presence || 7).to_i

  def support_check_of(klass) = klass.new(account: @account, user: @user, grant: @grant, zone: @zone)

  def support_campaign(value)
    check = support_check_of(Support::Checks::Campaigns)
    return check.call if value.blank?

    value.to_s.match?(/\A\d+\z/) ? check.call(campaign_id: value.to_i) : check.call(name: value.to_s)
  end

  # La bandeja por id o por nombre, entre las que la persona ve.
  def support_inbox(args)
    value = args['inbox'].to_s.strip
    return if value.blank?

    scope = @grant.admin? ? @account.inboxes : @account.inboxes.where(id: InboxMember.where(user_id: @user.id).select(:inbox_id))
    found = value.match?(/\A\d+\z/) ? scope.find_by(id: value) : nil
    found ||= scope.where('name ILIKE ?', "%#{ActiveRecord::Base.sanitize_sql_like(value)}%").order(:name).first
    found&.id || raise(ArgumentError, "No encontré la bandeja «#{value}» entre las tuyas.")
  end

  def support_brief(report)
    return report unless report.is_a?(Support::Report)

    data = report.to_h
    data.merge('findings' => data['findings'].first(SUPPORT_MAX_FINDINGS))
  end

  def support_solution_brief(solution)
    { id: solution.id, title: solution.title, steps: solution.steps, worked_for_companies: solution.accounts_count }
  end

  # Del vistazo con problemas: «Revisa a fondo «Ventas»» para tocar.
  def support_suggestions(reports)
    reports.grep(Support::Report).flat_map(&:problems).select { |finding| finding.code.end_with?('.overview') }
           .filter_map { |finding| finding.title[/«([^»]+)»/, 1] }.uniq.first(SUPPORT_MAX_SUGGESTIONS)
           .map { |name| "Revisa a fondo «#{name}»" }
  end
end
