# frozen_string_literal: true

# El siguiente paso de cada caso abierto. Cuenta, lo más próximo primero:
#   task       una tarea pendiente (su vencimiento o el fin del día programado)
#   meeting    una tarea agendada activa
#   recurring  una tarea que se repite activa en el caso (la próxima sale el día que toca)
#   agent      sin nada de lo anterior, un agente contestando su conversación (Seguimiento IA o
#              Agentes IA; uno pausado no cuenta, no está moviendo el caso)
# Sin ninguno, el caso se queda sin continuidad («Sin siguiente paso»).
# No aplica (nil) a los cerrados, cancelados, resueltos o en validación ni a las pospuestas (ya tienen
# fecha de regreso): lo mismo en la lista, el tablero, el filtro y la auditoría de Reglas de uso.
#   Cases::NextSteps.for(tickets, agents) → { ticket_id => { kind:, at:, overdue:, more: } }
#   agents = Cases::AgentStatus.for(tickets) (el robot de la lista; si no llega se calcula)
module Cases::NextSteps
  TRACKING_WORKING = %w[pending scheduled active].freeze

  module_function

  def applies?(ticket)
    CaseTicket::PENDING_STATUSES.include?(ticket.status) && !ticket.postponed?
  end

  # Los casos a los que se les pide siguiente paso.
  def applicable(scope)
    scope.where(status: CaseTicket::PENDING_STATUSES)
         .where.not('case_tickets.status = ? AND case_tickets.postponed_until IS NOT NULL',
                    CaseTicket.statuses[:waiting_on_customer])
  end

  def for(tickets, agents = nil)
    open = tickets.select { |t| applies?(t) }
    return {} if open.empty?

    items = items_for(open.map(&:id))
    agents ||= Cases::AgentStatus.for(open.reject { |t| items.key?(t.id) })
    open.to_h { |t| [t.id, summary(items.fetch(t.id, []), agents[t.id])] }
  end

  # Los que aplican sin tareas pendientes, agendadas activas, tareas que se repiten activas ni agente
  # contestando. Las de sin caso (case_ticket_id NULL) se excluyen: un NOT IN con NULL no devolvería nada.
  def without_next_step(scope)
    applicable(scope)
      .where.not(id: CaseTask.pending.where.not(case_ticket_id: nil).select(:case_ticket_id))
      .where.not(id: CaseMeeting.active.where.not(case_ticket_id: nil).select(:case_ticket_id))
      .where.not(id: TaskRecurrence.active.where.not(case_ticket_id: nil).select(:case_ticket_id))
      .where.not(id: Cases::AgentStatus.with_agent(scope, follow_up: %w[active], tracking: TRACKING_WORKING).select(:id))
  end

  def items_for(ids)
    (task_items(ids) + meeting_items(ids) + recurring_items(ids))
      .group_by(&:first).transform_values { |list| list.map(&:last) }
  end

  # La fecha de la tarea: su vencimiento o, si no, el fin del día programado.
  def task_items(ids)
    CaseTask.pending.where(case_ticket_id: ids).pluck(:case_ticket_id, :due_at, :planned_on).map do |id, due, planned|
      at = due || planned&.in_time_zone&.end_of_day
      [id, { kind: 'task', at: at, overdue: overdue?(at) }]
    end
  end

  def meeting_items(ids)
    CaseMeeting.active.where(case_ticket_id: ids).pluck(:case_ticket_id, :starts_at)
               .map { |id, starts| [id, { kind: 'meeting', at: starts, overdue: overdue?(starts) }] }
  end

  # La próxima vez que sale (nunca vencida: se crea sola ese día).
  def recurring_items(ids)
    TaskRecurrence.active.where(case_ticket_id: ids).pluck(:case_ticket_id, :next_on)
                  .map { |id, next_on| [id, { kind: 'recurring', at: next_on&.in_time_zone&.beginning_of_day, overdue: false }] }
  end

  def overdue?(time)
    time.present? && time < Time.current
  end

  # Lo más próximo con fecha; si nada tiene fecha, lo primero; sin nada, el agente que contesta.
  def summary(items, agent)
    return agent_step(agent) if items.empty?

    first = items.select { |i| i[:at] }.min_by { |i| i[:at] } || items.first
    first.merge(more: items.size - 1)
  end

  def agent_step(agent)
    return { kind: 'none' } unless agent && agent[:state] == 'active'

    { kind: 'agent', name: agent[:name], more: 0 }
  end
end
