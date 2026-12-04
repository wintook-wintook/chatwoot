# frozen_string_literal: true

# «Taller de uso interno» (capacidad :workshop_internal, 2026-12-01): lo que lleva gastado cada equipo de tu empresa
# (de una organización de uso interno) en sus órdenes: refacciones (part_orders: cantidad × costo) y horas de trabajo
# (case_time_entries) × el costo por hora de la cuenta (Profitability::Report.hourly_cost).
#
#   Workshop::InternalCost.call(account, asset_ids) → { asset_id => { parts:, hours:, labor:, total:, orders: } }
module Workshop::InternalCost
  module_function

  def call(account, asset_ids)
    orders = account.case_tickets.where(customer_asset_id: asset_ids).pluck(:id, :customer_asset_id).to_h
    return {} if orders.empty?

    parts = PartOrder.where(case_ticket_id: orders.keys).group(:case_ticket_id).sum('quantity * COALESCE(unit_cost, 0)')
    minutes = CaseTimeEntry.where(case_ticket_id: orders.keys).group(:case_ticket_id).sum(:minutes)
    per_hour = Profitability::Report.hourly_cost(account).to_f
    orders.group_by { |_id, asset| asset }.transform_values { |list| asset_row(list.map(&:first), parts, minutes, per_hour) }
  end

  def asset_row(ids, parts, minutes, per_hour)
    row(ids.sum { |id| parts[id].to_f }, ids.sum { |id| minutes[id].to_i } / 60.0, per_hour, ids.size)
  end

  def row(parts, hours, per_hour, count)
    labor = (hours * per_hour).round(2)
    { parts: parts.round(2), hours: hours.round(1), labor: labor, total: (parts + labor).round(2), orders: count }
  end
end
