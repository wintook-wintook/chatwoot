# frozen_string_literal: true

# Plan-Organizador-Sectores F2 · C-OBLIG — DAYS días antes de que venza una obligación que sigue pendiente, deja una
# tarea a su responsable (una sola vez: client_obligations.reminder_task_id). Si no hay responsable ni dueño de la
# organización, va a un administrador.
class Obligations::Reminders
  DAYS = 3

  def initialize(account, today: Date.current)
    @account = account
    @today = today
  end

  def call
    due_soon.find_each.count { |row| remind!(row) }
  end

  private

  def due_soon
    ClientObligation.where(account_id: @account.id, reminder_task_id: nil).pending.where(due_on: @today..(@today + DAYS))
                    .includes(:obligation_type, obligation_assignment: %i[organization contact user])
  end

  def remind!(row)
    assignment = row.obligation_assignment
    owner = assignment.owner || @account.administrators.first
    return false unless owner

    task = CaseTask.create!(account: @account, assignee: owner, organization_id: assignment.organization_id,
                            contact_id: assignment.contact_id || assignment.organization&.contacts&.order(:id)&.pick(:id),
                            title: title(row, assignment).first(255), due_at: row.due_on.in_time_zone.change(hour: 10),
                            description: 'Calendario de obligaciones: márcala como hecha en Servicio › Obligaciones al presentarla.')
    row.update!(reminder_task_id: task.id)
  end

  def title(row, assignment)
    "Presentar «#{row.obligation_type.name}» de #{assignment.client_name} (vence #{row.due_on.strftime('%d/%m')})"
  end
end
