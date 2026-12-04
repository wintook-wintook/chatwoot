# Plan-Servicio-Taller-Equipos T7/T8 — lo de taller que se ve de varias órdenes a la vez (tarjeta del Tablero, Dali):
# identificador y equipo, técnico, fecha promesa (y si ya se pasó), días en la etapa actual, refacciones que espera y
# si es garantía. Días en la etapa = desde el último cambio de etapa o de estado (como las oportunidades estancadas).
#
#   Workshop::Board.cards(orders) → { order_id => { identifier:, equipment:, technician:, promised_at:, overdue:,
#                                                   days_in_stage:, pending_parts:, warranty_claim: } }
module Workshop::Board
  STAGE_EVENTS = %w[assigned in_diagnosis escalated resolved validating closed reopened status_changed column_changed].freeze
  SECONDS_PER_DAY = 86_400.0

  module_function

  def cards(orders)
    orders = orders.select(&:workshop?)
    return {} if orders.empty?

    since = stage_changes(orders.map(&:id))
    parts = PartOrder.pending.where(case_ticket_id: orders.map(&:id)).group_by(&:case_ticket_id)
    orders.to_h { |order| [order.id, card(order, since[order.id], parts[order.id])] }
  end

  def card(order, changed_at, parts)
    asset = order.customer_asset
    { identifier: asset&.identifier, equipment: asset&.equipment_type&.name || asset&.name,
      technician: order.assignee&.name, promised_at: order.due_at, overdue: order.promise_overdue?,
      days_in_stage: ((Time.current - (changed_at || order.created_at)) / SECONDS_PER_DAY).floor,
      pending_parts: Array(parts).map(&:description), warranty_claim: order.warranty_of_id.present? }
  end

  def stage_changes(ids)
    CaseEvent.where(case_ticket_id: ids, event_type: STAGE_EVENTS).group(:case_ticket_id).maximum(:created_at)
  end
end
