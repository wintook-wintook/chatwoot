# frozen_string_literal: true

# Plan-Organizador-Sectores F2 · C-OBLIG — el calendario de obligaciones de la cuenta:
#   generate!(period)            crea las obligaciones del mes que faltan (idempotente: una por asignación y mes)
#   board(period, user_id:)      tablero cliente × obligación del mes, con su estado (pendiente, hecha, no aplica, vencida)
#   upcoming(days:)              lo pendiente que vence en los próximos días (para Dali)
#   Obligations::Calendar.new(account).board('2026-12')
class Obligations::Calendar
  def self.period_of(date) = date.strftime('%Y-%m')

  def initialize(account, today: Date.current)
    @account = account
    @today = today
  end

  def generate!(period)
    assignments.find_each do |assignment|
      type = assignment.obligation_type
      next unless type.active && type.due_in?(period)

      ClientObligation.find_or_create_by!(obligation_assignment_id: assignment.id, period: period) do |row|
        row.account_id = @account.id
        row.obligation_type_id = type.id
        row.due_on = type.due_on(period)
      end
    rescue ActiveRecord::RecordNotUnique
      next
    end
  end

  def board(period, user_id: nil)
    generate!(period)
    rows = rows_for(period, user_id)
    types = rows.map(&:obligation_type).uniq.sort_by { |t| [t.position, t.name] }
    { period: period, types: types.map { |t| { id: t.id, name: t.name } },
      clients: clients(rows), counts: counts(rows) }
  end

  def upcoming(days: 7, user_id: nil)
    scope = ClientObligation.where(account_id: @account.id).pending.where(due_on: ..(@today + days))
                            .includes(:obligation_type, obligation_assignment: %i[organization contact user])
    scope = scope.joins(:obligation_assignment).where(obligation_assignments: { user_id: user_id }) if user_id
    scope.order(:due_on).limit(50).map { |row| cell(row).merge(client: row.obligation_assignment.client_name, obligation: row.obligation_type.name) }
  end

  def cell(row)
    { id: row.id, state: row.state(@today), due_on: row.due_on.iso8601, done_at: row.done_at&.iso8601,
      done_by: row.done_by&.name, note: row.note }
  end

  private

  def assignments
    ObligationAssignment.where(account_id: @account.id).active.includes(:obligation_type)
  end

  def rows_for(period, user_id)
    scope = ClientObligation.where(account_id: @account.id, period: period)
                            .joins(:obligation_assignment).where(obligation_assignments: { active: true })
                            .includes(:obligation_type, :done_by, obligation_assignment: %i[organization contact user])
    user_id.present? ? scope.where(obligation_assignments: { user_id: user_id }) : scope
  end

  def clients(rows)
    list = rows.group_by { |r| r.obligation_assignment.client_key }.map { |key, group| client_row(key, group) }
    list.sort_by { |c| c[:name].downcase }
  end

  def client_row(key, group)
    assignment = group.first.obligation_assignment
    { key: key, name: assignment.client_name, organization_id: assignment.organization_id, contact_id: assignment.contact_id,
      user: assignment.user&.name, cells: group.to_h { |r| [r.obligation_type_id, cell(r)] } }
  end

  def counts(rows)
    rows.map { |r| r.state(@today) }.tally
  end
end
