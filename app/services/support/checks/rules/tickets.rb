# Agente de soporte · F18 (docs/agente_soporte_plan.md §10.1), reglas de Tickets: «el caso no se asignó», «no me avisó
# del vencimiento». Lee las Reglas de automatización (CaseRule) y las Políticas SLA (CaseSlaPolicy) contra ESE caso,
# sin cambiar nada: qué regla lo asignaría, por qué no lo hizo (no se cumplió una condición, el responsable fijo del
# contacto gana, la persona o el equipo de la regla ya no existe) y si alguien recibe aviso al vencer.
#   Support::Checks::Rules::Tickets.new(account:, user:, grant:, zone:).call(ticket: '123' | 'SOP-0042')
class Support::Checks::Rules::Tickets
  RULES = 'Tickets › Reglas de automatización'.freeze
  SLA = 'Tickets › Políticas SLA'.freeze
  ASSIGN = %w[assign_agent assign_team].freeze
  # Con el mensaje que lo creó no se puede volver a evaluar: se dice, no se adivina.
  UNKNOWN_FIELDS = %w[message_content].freeze
  FIELD_NAMES = { 'case_type' => 'el tipo', 'origin' => 'el origen', 'priority' => 'la prioridad', 'status' => 'el estado',
                  'sla_status' => 'el SLA', 'message_content' => 'el texto del mensaje', 'category' => 'la categoría',
                  'time_without_response_min' => 'los minutos sin respuesta', 'ticket_kind' => 'el tipo de ticket' }.freeze

  TEXTS = {
    'no_assign_rules' => {
      title: 'Ninguna regla asigna casos solos',
      detail: 'Sin una regla con «Asignar agente» o «Asignar equipo», los casos quedan sin asignar hasta que alguien los tome.',
      action: 'Crea una regla que asigne (por tipo, origen o prioridad).'
    },
    'no_due' => {
      title: 'Este caso no tiene vencimiento, por eso no avisa',
      detail: 'No tiene fecha puesta y no hay una Política SLA con tiempo de resolución para su prioridad (%<priority>s) y su tipo.',
      action: 'Ponle fecha de vencimiento en su ficha, o crea una Política SLA.'
    },
    'no_overdue_notice' => {
      title: 'Nadie recibe aviso cuando un caso vence',
      detail: 'Al vencer, el caso se marca «SLA vencido» y se revisan las reglas; ninguna avisa.',
      action: 'Crea una regla: si el SLA es «vencido» → «Avisar a un agente».'
    }
  }.freeze

  def initialize(account:, user:, grant:, zone: Time.zone)
    @account = account
    @user = user
    @grant = grant
    @zone = zone
  end

  def call(ticket: nil)
    raise ArgumentError, 'Tu rol no entra a Tickets.' unless @grant.case_area_allowed?

    @ticket = find_ticket(ticket)
    @rules = CaseRule.where(account: @account).enabled.to_a
    head = "El caso «#{@ticket.title.to_s.truncate(60)}»#{" (#{@ticket.folio})" if @ticket.folio.present?}"
    Support::Report.new(check: 'module_rules', target: head, findings: assignment_findings + due_findings)
  end

  private

  def at(time) = time.in_time_zone(@zone).strftime('%d/%m a las %H:%M')
  attr_reader :rules

  def find_ticket(value)
    scope = CaseTicket.where(account_id: @account.id)
    found = scope.find_by(folio: value.to_s.strip.upcase) || (value.to_s.match?(/\A\d+\z/) && scope.find_by(id: value))
    found || raise(ArgumentError, 'Dime el número o folio del caso (lo ves arriba en su ficha).')
  end

  # ---- asignación ----
  def assignment_findings
    return [assigned_finding] if assigned?

    owner = @ticket.contact&.effective_owner_id
    return [owner_finding(owner)] if owner

    assigning = rules.select { |rule| assigns?(rule) }
    assigning.empty? ? [text_finding('no_assign_rules', 'warn', RULES)] : assigning.map { |rule| assign_rule_finding(rule) }
  end

  def assigned? = @ticket.assignee_id.present? || @ticket.team_id.present?

  def assigns?(rule) = Array(rule.actions).any? { |action| ASSIGN.include?(action['type']) }

  def owner_finding(owner)
    finding('rules.tickets.owner', 'warn', 'Su contacto tiene responsable fijo: las reglas no lo reasignan',
            detail: "Responsable: #{User.find_by(id: owner)&.name}.")
  end

  def assigned_finding
    who = [@ticket.assignee&.name, (@ticket.team && "equipo #{@ticket.team.name}")].compact.join(' · ')
    finding('rules.tickets.assigned', 'ok', "Está asignado a #{who}")
  end

  def assign_rule_finding(rule)
    missing = Array(rule.actions).select { |action| ASSIGN.include?(action['type']) }.filter_map { |action| missing_target(action) }
    if missing.any?
      return finding('rules.tickets.rule_target_missing', 'fail', "La regla «#{rule.name}» asigna a alguien que ya no existe",
                     detail: missing.join(' · '), where: RULES, action: 'Edítala y elige a la persona o el equipo de nuevo.',
                     fix: target_fix(rule))
    end

    failed = failed_condition(rule.conditions)
    return finding('rules.tickets.rule_matches', 'unknown', "La regla «#{rule.name}» sí aplica a este caso", detail: matches_detail) unless failed

    finding('rules.tickets.rule_not_matched', 'warn', "La regla «#{rule.name}» no aplicó", detail: failed, where: RULES)
  end

  # B1 (F22): la primera acción de asignar cuyo destino ya no existe.
  def target_fix(rule)
    index = Array(rule.actions).each_index.find { |i| ASSIGN.include?(rule.actions[i]['type']) && missing_target(rule.actions[i]) }
    { key: 'rule_target', params: { rule_id: rule.id, index: index, type: rule.actions[index]['type'] } } if index
  end

  def matches_detail
    'Hoy sí se cumple; quizá cuando se creó no (cambió algo después), se asignó a mano y luego se quitó, o una regla anterior ' \
      'se detuvo antes. Si quieres, reasígnalo a mano.'
  end

  def missing_target(action)
    value = action['value'].to_s
    if action['type'] == 'assign_agent'
      return if @account.users.find_by(name: value) || @account.users.find_by(id: value[/\A\d+\z/])

      "la persona «#{value}»"
    else
      return if @account.teams.find_by(name: value) || @account.teams.find_by(id: value[/\A\d+\z/])

      "el equipo «#{value}»"
    end
  end

  # La primera condición que no se cumple, en palabras (o nil si todas se cumplen).
  def failed_condition(conditions)
    engine = Cases::RuleEngineService.new(@ticket)
    Array(conditions).each do |condition|
      field = condition['field'].to_s
      return "Depende de #{FIELD_NAMES.fetch(field, field)}: solo se revisa cuando llega el mensaje." if UNKNOWN_FIELDS.include?(field)
      next if engine.send(:conditions_match?, [condition])

      return "Pide que #{FIELD_NAMES.fetch(field, field)} sea «#{shown(field, condition['value'])}» y este caso tiene " \
             "«#{shown(field, engine.send(:field_value, field))}»."
    end
    nil
  end

  def shown(field, value)
    return Array(value).map { |id| CaseType.find_by(id: id)&.name || id }.join(', ') if field == 'case_type'

    Array(value).join(', ').presence || 'nada'
  end

  # ---- vencimiento ----
  def due_findings
    return [] if finished?
    return [no_sla_class] unless sla_class?

    due = @ticket.effective_due_at
    return [no_due] unless due

    [finding('rules.tickets.due', @ticket.sla_status == 'overdue' ? 'warn' : 'ok', "Vence el #{at(due)} (SLA: #{sla_name})"), notice_finding]
  end

  def sla_name = { 'on_time' => 'a tiempo', 'at_risk' => 'en riesgo', 'overdue' => 'vencido' }.fetch(@ticket.sla_status, @ticket.sla_status)

  def finished? = @ticket.resolved? || @ticket.closed? || @ticket.cancelled?
  def sla_class? = CaseType.classes_with(:sla).include?(@ticket.case_type&.case_class || 'support')

  CLASS_NAMES = { 'commercial' => 'Oportunidad', 'work_order' => 'Orden de trabajo', 'project' => 'Proyecto' }.freeze

  def no_sla_class
    name = CLASS_NAMES.fetch(@ticket.case_type.case_class, @ticket.case_type.case_class)
    finding('rules.tickets.no_sla_class', 'warn', "Es de tipo «#{@ticket.case_type.name}» (#{name}): no lleva SLA",
            detail: 'Solo los casos de Soporte se marcan «SLA vencido» y avisan al vencer. Este se sigue por sus tareas y su fecha.')
  end

  def no_due = text_finding('no_due', 'warn', SLA, priority: @ticket.priority)

  # Al vencer solo se corren las reglas: avisa quien tenga una con «Avisar a un agente».
  def notice_finding
    notify = rules.select do |rule|
      Array(rule.actions).any? { |action| action['type'] == 'notify_agent' } &&
        Array(rule.conditions).any? { |condition| condition['field'] == 'sla_status' }
    end
    return text_finding('no_overdue_notice', 'warn', RULES) if notify.empty?

    finding('rules.tickets.overdue_notice', 'ok', "Al vencer avisa la regla «#{notify.first.name}»")
  end

  # Los textos largos (TEXTS): título, detalle y qué hacer.
  def text_finding(key, status, where, **vars)
    text = TEXTS.fetch(key).transform_values { |value| format(value, vars) }
    finding("rules.tickets.#{key}", status, text[:title], detail: text[:detail], action: text[:action], where: where)
  end

  def finding(code, status, title,
              **opts)
    Support::Finding.new(code: code, status: status, title: title, **opts.slice(:detail, :action, :where, :fix))
  end
end
