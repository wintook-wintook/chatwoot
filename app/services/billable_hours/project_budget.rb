# frozen_string_literal: true

# Horas estimadas contra reales en proyectos (F1.3, C-HORAS-COBR): las reales son todo el tiempo dedicado al proyecto
# y a sus casos hijos (cualquier clase: soporte, órdenes); las estimadas, las del proyecto y sus hijos
# (case_tickets.estimated_hours). Contra el presupuesto de horas (budget_hours) avisa al 80 % y al 100 % con una
# tarea al responsable, una vez por presupuesto (metadata['hours_alerts'] = { 'budget' => 40.0, 'sent' => [80] }).
#
#   BillableHours::ProjectBudget.new(project).summary → { actual_hours:, estimated_hours:, budget_hours:, percent: }
#   BillableHours::ProjectBudget.alert_all!(account)  (Contracts::DailyJob)
class BillableHours::ProjectBudget
  THRESHOLDS = [80, 100].freeze

  def self.alert_all!(account)
    return 0 unless BillableHours.on?(account)

    account.case_tickets.of_class('project').where('budget_hours > 0').where.not(status: CaseTicket::CLOSED_STATUSES)
           .find_each.count { |project| new(project).alert! }
  end

  def initialize(project)
    @project = project
  end

  def ids = @ids ||= [@project.id, *@project.project_children.pluck(:id)]

  # Por caso: lo de sus entradas de tiempo; si no tiene, sus horas reales capturadas a mano (actual_hours).
  def actual_hours
    logged = CaseTimeEntry.where(case_ticket_id: ids).group(:case_ticket_id).sum(:minutes)
    manual = CaseTicket.where(id: ids - logged.keys).sum(:actual_hours).to_f
    ((logged.values.sum / 60.0) + manual).round(2)
  end

  def estimated_hours = CaseTicket.where(id: ids).sum(:estimated_hours).to_f.round(2)

  def summary
    budget = @project.budget_hours.to_f
    actual = actual_hours
    { actual_hours: actual, estimated_hours: estimated_hours, budget_hours: budget.positive? ? budget : nil,
      percent: budget.positive? ? (actual * 100 / budget).round : nil }
  end

  # Tarea al responsable al cruzar el 80 % y el 100 % (si cambia el presupuesto, vuelve a avisar).
  def alert!
    data = summary
    return false unless data[:percent]

    sent = already_sent(data[:budget_hours])
    due = THRESHOLDS.select { |t| data[:percent] >= t } - sent
    return false if due.empty?

    task!(due.max, data)
    alerts = { 'budget' => data[:budget_hours], 'sent' => (sent + due).uniq }
    @project.update_columns(metadata: @project.metadata.to_h.merge('hours_alerts' => alerts)) # rubocop:disable Rails/SkipsModelValidations
    true
  end

  private

  # Lo ya avisado de este presupuesto (si cambió el presupuesto, empieza de cero).
  def already_sent(budget)
    state = @project.metadata.to_h['hours_alerts'].to_h
    state['budget'].to_s == budget.to_s ? Array(state['sent']) : []
  end

  def task!(threshold, data)
    owner = @project.assignee || @project.account.administrators.first
    title = if threshold >= 100
              "El proyecto #{@project.folio} ya usó todas sus horas (#{data[:actual_hours]} de #{data[:budget_hours]} h)"
            else
              "El proyecto #{@project.folio} va en el #{data[:percent]} % de sus horas"
            end
    CaseTask.create!(account: @project.account, case_ticket: @project, assignee: owner, title: title.first(255),
                     due_at: 1.day.from_now.change(hour: 10),
                     description: "Reales #{data[:actual_hours]} h · estimadas #{data[:estimated_hours]} h · presupuesto " \
                                  "#{data[:budget_hours]} h. Revisa el alcance o ajusta el presupuesto con el cliente.")
  end
end
