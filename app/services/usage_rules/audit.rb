# frozen_string_literal: true

# Reglas de uso (N-REGLAS) — Inicio › Mi resumen › Reglas de uso: cómo va cada persona con las
# reglas que el administrador prendió (UsageRules::Catalog). Por regla y persona: cuántas cosas
# se revisaron (total) y cuántas no cumplen (failing).
#
# Quién ve a quién lo decide Roles y permisos, por área de la regla: con «todo» o «ver» en el área
# se ven las cifras de todos; con «solo lo suyo», solo las propias (las de otros van en nil).
#
#   UsageRules::Audit.new(account:, user:, team_id:).build
#   UsageRules::Audit.new(account:, user:).items(rule:, user_id:) → lo que no cumple, para corregirlo
class UsageRules::Audit
  # Área de la regla → áreas de permisos que dejan ver al equipo (casos = Ventas o Servicio).
  ACCESS_AREAS = { 'cases' => %w[sales service], 'sales' => %w[sales], 'agenda' => %w[agenda],
                   'conversations' => %w[conversations] }.freeze
  TEAM_LEVELS = %w[all view].freeze
  # Las que todavía no se calculan (se pueden prender; la pantalla dice «pronto»).
  NOT_YET = %w[stale_opportunities quote_follow_up postponed_tasks].freeze
  ITEMS_LIMIT = 50

  def initialize(account:, user:, team_id: nil)
    @account = account
    @user = user
    @team_id = team_id.presence&.to_i
  end

  def build
    rules = active_rules
    people = visible_people(rules)
    rows = people.map { |person| person_row(person, rules) }
    { rules: rules.map { |r| r.slice(:key, :area, :unit, :value, :pending) },
      team_view: rules.any? { |r| r[:team] }, people: rows.sort_by { |r| [r[:score] || 101, r[:name].to_s] },
      team: team_summary(rules, rows) }
  end

  # Lo que no cumple una persona en una regla (para «Corregir»), si quien pregunta puede verlo.
  def items(rule:, user_id:)
    definition = active_rules.find { |r| r[:key] == rule.to_s && !r[:pending] }
    return [] unless definition && (user_id.to_i == @user.id || definition[:team])

    send("#{rule}_failing", user_id.to_i, definition[:value]).limit(ITEMS_LIMIT).map { |record| item_json(record) }
  end

  private

  attr_reader :account

  def settings = CaseSetting.for_account(account)

  def grant = @grant ||= account.account_users.find_by(user_id: @user.id)&.access_grant

  def team_view?(area)
    grant && ACCESS_AREAS.fetch(area).any? { |a| TEAM_LEVELS.include?(grant.level(a)) }
  end

  def active_rules
    @active_rules ||= begin
      effective = settings.usage_rules_effective
      UsageRules::Catalog.definitions.select { |d| effective.dig(d[:key], 'on') }.map do |d|
        d.merge(value: effective.dig(d[:key], 'value'), pending: NOT_YET.include?(d[:key]), team: team_view?(d[:area]))
      end
    end
  end

  def visible_people(rules)
    return [@user] unless rules.any? { |r| r[:team] }

    users = account.users.order(:name)
    users = users.where(id: TeamMember.where(team_id: @team_id).select(:user_id)) if @team_id
    users.to_a
  end

  def person_row(person, rules)
    own = person.id == @user.id
    checks = rules.reject { |r| r[:pending] }.to_h do |rule|
      next [rule[:key], nil] unless own || rule[:team]

      [rule[:key], { total: send("#{rule[:key]}_scope", person.id).count,
                     failing: send("#{rule[:key]}_failing", person.id, rule[:value]).count }]
    end
    { user_id: person.id, name: person.name, thumbnail: person.avatar_url, me: own,
      score: score(checks.values.compact), rules: checks }
  end

  # % de cosas en orden de todas las reglas medidas; nil si no tiene nada que revisar.
  def score(checks)
    total = checks.sum { |c| c[:total] }
    return nil if total.zero?

    (100.0 * (total - checks.sum { |c| [c[:failing], c[:total]].min }) / total).round
  end

  # Cómo va el equipo en cada regla que se ve completa.
  def team_summary(rules, rows)
    rules.select { |r| r[:team] && !r[:pending] }.to_h do |rule|
      [rule[:key], summary_of(rows.filter_map { |row| row[:rules][rule[:key]] })]
    end
  end

  def summary_of(checks)
    { total: checks.sum { |c| c[:total] }, failing: checks.sum { |c| c[:failing] },
      people_failing: checks.count { |c| c[:failing].positive? }, score: score(checks) }
  end

  # ── Las reglas: _scope = lo que se revisa · _failing = lo que no cumple ──────────────────────

  def open_cases(user_id)
    account.case_tickets.where(assignee_id: user_id, status: CaseTicket::PENDING_STATUSES)
  end

  def open_opportunities(user_id) = open_cases(user_id).of_class('commercial').where(postponed_until: nil)

  def next_step_scope(user_id) = Cases::NextSteps.applicable(open_cases(user_id))
  def next_step_failing(user_id, _value) = Cases::NextSteps.without_next_step(open_cases(user_id))

  def follow_up_agent_scope(user_id) = open_opportunities(user_id)
  def follow_up_agent_failing(user_id, _value) = Cases::AgentStatus.without_agent(open_opportunities(user_id))

  def close_date_scope(user_id) = open_opportunities(user_id).where.not(expected_close_at: nil)

  def close_date_failing(user_id, days)
    open_opportunities(user_id).where(expected_close_at: ...(Time.zone.today - days.to_i))
  end

  def complete_opportunity_scope(user_id) = open_opportunities(user_id)

  def complete_opportunity_failing(user_id, _value)
    open_opportunities(user_id).where('case_tickets.expected_close_at IS NULL OR COALESCE(case_tickets.amount, 0) = 0')
  end

  def tasks(user_id) = CaseTask.where(account_id: account.id, assignee_id: user_id).pending
  def overdue_tasks_scope(user_id) = tasks(user_id)
  def overdue_tasks_failing(user_id, days) = tasks(user_id).where(due_at: ...(Time.current - days.to_i.days))

  # Agendadas de las que la persona es organizadora: las activas que ya terminaron hace más de
  # la tolerancia siguen sin reporte (al reportarse cambian de estado).
  def meetings(user_id) = CaseMeeting.where(account_id: account.id, organizer_id: user_id).active
  def unreported_meetings_scope(user_id) = meetings(user_id).where(ends_at: ...Time.current)

  def unreported_meetings_failing(user_id, hours)
    meetings(user_id).where(ends_at: ...(Time.current - hours.to_i.hours))
  end

  def conversations(user_id) = account.conversations.open.where(assignee_id: user_id)
  def unanswered_conversations_scope(user_id) = conversations(user_id)

  def unanswered_conversations_failing(user_id, hours)
    conversations(user_id).where(waiting_since: ...(Time.current - hours.to_i.hours))
  end

  # ── Para «Corregir» ────────────────────────────────────────────────────────────────────────

  def item_json(record)
    case record
    when CaseTicket then { kind: 'case', id: record.id, title: record.title, folio: record.folio, at: record.expected_close_at }
    when CaseTask then { kind: 'task', id: record.id, title: record.title, case_ticket_id: record.case_ticket_id, at: record.due_at }
    when CaseMeeting
      { kind: 'meeting', id: record.id, title: record.title, case_ticket_id: record.case_ticket_id, at: record.starts_at }
    else { kind: 'conversation', id: record.display_id, title: record.contact&.name, at: record.waiting_since }
    end
  end
end
