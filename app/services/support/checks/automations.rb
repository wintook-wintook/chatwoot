# Agente de soporte · F13 (docs/agente_soporte_plan.md §10.1): «mi automatización no hizo nada».
#   Support::Checks::Automations.new(account:, user:, grant:, zone:).call                         → todas, de un vistazo
#   …call(rule: 'Bienvenida')  /  …call(rule: 12, conversation: 648)                           → una a fondo
# Solo el Administrador (las automatizaciones viven en Ajustes).
# A fondo: prendida o no · condiciones válidas · qué evento la dispara y qué pide, en palabras · sus últimas ejecuciones
# (Support::AutomationLog, 7 días): cuántas se cumplieron, cuántas no y qué acción falló con qué error · y, con una
# conversación, si se evaluó ahí y, si no se cumplió, cuál condición no se cumple hoy.
class Support::Checks::Automations
  OVERVIEW_MAX = 15

  def initialize(account:, user:, grant:, zone: Time.zone)
    @account = account
    @user = user
    @grant = grant
    @zone = zone
    @words = Support::AutomationWords.new(account)
  end

  def call(rule: nil, conversation: nil)
    raise ArgumentError, 'Las automatizaciones solo las ve el Administrador: pídele que lo revise.' unless @grant.admin?
    return overview if rule.blank?

    found = find_rule(rule)
    conv = conversation.present? ? find_conversation(conversation) : nil
    Support::Report.new(check: 'automation', target: "Automatización «#{found.name}»", findings: rule_findings(found, conv).compact)
  end

  private

  def rules = @account.automation_rules
  def at(time) = Time.zone.parse(time.to_s).in_time_zone(@zone).strftime('%d/%m a las %H:%M')

  def find_rule(value)
    found = value.to_s.match?(/\A\d+\z/) ? rules.find_by(id: value) : nil
    found ||= rules.where('name ILIKE ?', "%#{ActiveRecord::Base.sanitize_sql_like(value.to_s)}%").order(:id).first
    found || raise(ArgumentError, 'No encontré esa automatización.')
  end

  def find_conversation(display_id)
    @account.conversations.find_by(display_id: display_id.to_s.delete('#')) || raise(ArgumentError, 'No encontré esa conversación.')
  end

  # ---- todas ----
  def overview
    list = rules.order(active: :desc, id: :asc).limit(OVERVIEW_MAX)
    findings = list.map { |rule| overview_finding(rule) }
    findings = [finding('automation.none', 'ok', 'No tienes automatizaciones')] if findings.empty?
    Support::Report.new(check: 'automation', target: 'Tus automatizaciones', findings: findings)
  end

  def overview_finding(rule)
    title = "«#{rule.name}» (#{@words.event(rule.event_name)})"
    return finding('automation.overview', 'warn', title, detail: 'Está apagada.', rule: rule) unless rule.active

    runs = Support::AutomationLog.read(rule.id)
    broken = runs.select { |run| broken?(run) }
    return finding('automation.overview', 'fail', title, detail: broken_text(broken.first), rule: rule) if broken.any?

    finding('automation.overview', 'ok', title, detail: runs_text(runs))
  end

  # ---- una a fondo ----
  def rule_findings(rule, conversation)
    runs = Support::AutomationLog.read(rule.id)
    [
      state_finding(rule),
      validity_finding(rule),
      finding('automation.rule.what', 'ok', "Se dispara con «#{@words.event(rule.event_name)}»", detail: what_text(rule)),
      runs_finding(rule, runs),
      *failures_findings(rule, runs),
      conversation && conversation_finding(rule, runs, conversation)
    ]
  end

  def state_finding(rule)
    return finding('automation.rule.active', 'ok', 'Está prendida') if rule.active

    finding('automation.rule.inactive', 'fail', 'Está apagada: no corre con nada', action: 'Préndela con el interruptor.', rule: rule)
  end

  def validity_finding(rule)
    return if AutomationRules::ConditionValidationService.new(rule).perform

    finding('automation.rule.invalid_conditions', 'fail', 'Una de sus condiciones ya no es válida y por eso nunca se cumple',
            detail: 'Suele pasar con un atributo personalizado que se borró o cambió de tipo.',
            action: 'Abre la automatización y vuelve a elegir la condición.', rule: rule)
  end

  def what_text(rule)
    joiner = rule.conditions.any? { |hash| hash['query_operator'].to_s.casecmp('or').zero? } ? ' o ' : ' y '
    conditions = rule.conditions.map { |hash| @words.condition(hash) }.join(joiner)
    actions = rule.actions.map { |hash| @words.action(hash) }.join(', ')
    "Si #{conditions.presence || '(sin condiciones)'} → #{actions.presence || '(sin acciones)'}"
  end

  def runs_finding(rule, runs)
    if runs.empty?
      return finding('automation.rule.no_runs', 'warn', "No ha corrido #{Support::AutomationLog.window_text(@zone)}",
                     detail: "Corre solo cuando pasa «#{@words.event(rule.event_name)}» en una conversación.")
    end

    finding('automation.rule.runs', 'ok', 'Lo que ha pasado en sus últimas ejecuciones', detail: runs_text(runs))
  end

  def runs_text(runs)
    return "No ha corrido #{Support::AutomationLog.window_text(@zone)}." if runs.empty?

    counts = runs.group_by { |run| run['result'] }.transform_values(&:size)
    "De sus últimas #{runs.size}: se cumplió #{counts.fetch('matched', 0)}, no se cumplió #{counts.fetch('no_match', 0)}; " \
      "la última, el #{at(runs.first['at'])}."
  end

  def broken?(run) = run['failures'].present? || %w[invalid error].include?(run['result'])

  def broken_text(run)
    failure = Array(run['failures']).first
    what = failure ? "«#{@words.action('action_name' => failure['action'])}» falló: #{failure['error']}" : 'Sus condiciones dieron error.'
    "#{what} (#{at(run['at'])}, conversación ##{run['display_id']})"
  end

  def failures_findings(rule, runs)
    runs.select { |run| broken?(run) }.group_by { |run| Array(run['failures']).first&.dig('action') || run['result'] }.map do |key, group|
      finding("automation.rule.failed.#{key}", 'fail', "Falló #{group.size} #{group.size == 1 ? 'vez' : 'veces'}: #{broken_text(group.first)}",
              action: 'Revisa esa acción (que el agente, equipo, etiqueta, campaña o agente IA todavía exista).', rule: rule)
    end
  end

  def conversation_finding(rule, runs, conversation)
    mine = runs.find { |run| run['conversation_id'] == conversation.id }
    return not_evaluated(rule, conversation) unless mine

    if mine['result'] == 'matched' && !broken?(mine)
      return finding('automation.conversation.ran', 'ok', "Se cumplió en la conversación ##{conversation.display_id} el #{at(mine['at'])} " \
                                                          'y corrió sus acciones')
    end
    return if broken?(mine) # ya lo dice failures_findings

    no_match(rule, conversation, mine)
  end

  def not_evaluated(rule, conversation)
    finding('automation.conversation.not_evaluated', 'warn', "No se evaluó con la conversación ##{conversation.display_id}",
            detail: "#{Support::AutomationLog.window_text(@zone).upcase_first} no pasó «#{@words.event(rule.event_name)}» en esa conversación, " \
                    'o pasó cuando la automatización todavía no existía o estaba apagada.')
  end

  def no_match(rule, conversation, run)
    failing = @words.failing(rule, conversation)
    detail = if failing.any?
               "Hoy no se cumple: #{failing.map { |hash| @words.condition(hash) }.join('; ')}."
             else
               'Hoy sí se cumplirían; en ese momento algo era distinto (o era una condición de «cambió»).'
             end
    finding('automation.conversation.no_match', 'warn',
            "En la conversación ##{conversation.display_id} no se cumplieron sus condiciones (#{at(run['at'])})",
            detail: detail, action: 'Si debía cumplirse, ajusta esa condición en la automatización.', rule: rule)
  end

  # opts: detail, action, rule (para el «dónde»)
  def finding(code, status, title, **opts)
    Support::Finding.new(code: code, status: status, title: title, detail: opts[:detail], action: opts[:action],
                         where: opts[:rule] && @words.where(opts[:rule]))
  end
end
