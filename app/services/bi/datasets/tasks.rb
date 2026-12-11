# frozen_string_literal: true

# Tablero de control — tareas: las vencidas (foto de ahora) y las terminadas en el periodo. Las de casos que el usuario
# ve y las sueltas suyas (o de todos si ve la Agenda de todos), como Mi día.
class Bi::Datasets::Tasks < Bi::Datasets::Base
  def measure(metric, range, filters)
    case metric.key
    when 'tasks.overdue' then number(overdue(filters).count)
    when 'tasks.completed' then number(scope(filters).done.where(completed_at: range).count)
    end
  end

  def breakdown(metric, _dim, range, filters)
    tasks = metric.key == 'tasks.overdue' ? overdue(filters) : scope(filters).done.where(completed_at: range)
    by_user(tasks.group(:assignee_id).count)
  end

  def rows(_metric, filters)
    overdue(filters).includes(:assignee, :case_ticket).order(:due_at).limit(LIST_LIMIT).map do |task|
      due = task.due_at.in_time_zone(ctx.zone).strftime('%d/%m/%Y')
      { label: task.title, detail: [task.assignee&.name, task.case_ticket&.folio, due].compact.join(' · '),
        path: task.case_ticket_id ? "#{base_path}/tickets/#{task.case_ticket_id}" : "#{base_path}/tickets/tasks", assignee_id: task.assignee_id }
    end
  end

  private

  def scope(filters)
    tasks = @account.case_tasks
    unless ctx.admin?
      cases = ctx.grant.case_tickets(@account.case_tickets).select(:id)
      loose = tasks.where(case_ticket_id: nil)
      loose = loose.where(assignee_id: ctx.user&.id) if ctx.grant.own?(:agenda)
      tasks = tasks.where(case_ticket_id: cases).or(loose)
    end
    ids = seller_ids(filters, :agenda)
    ids ? tasks.where(assignee_id: ids) : tasks
  end

  def overdue(filters) = scope(filters).pending.where(due_at: ...ctx.today.in_time_zone(ctx.zone).beginning_of_day)
end
