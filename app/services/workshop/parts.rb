# Plan-Servicio-Taller-Equipos T4 — refacciones pedidas de una orden de taller y lo que cuesta la orden:
#   pending_text   «balatas (llega jueves 4) · filtro» para la tarjeta y la orden
#   arrive!        la marca como llegada (Workshop::Flow avisa y, si era la última, la orden sigue)
#   margin         cobrado (materiales y servicios de la orden) − costo (refacciones pedidas y, de lo demás, el costo
#                  del Catálogo)
module Workshop::Parts
  module_function

  def pending_text(order)
    order.part_orders.pending.order(:expected_on, :id).map do |part|
      part.expected_on ? "#{part.description} (#{I18n.l(part.expected_on, format: '%a %-d')})" : part.description
    end.join(' · ')
  end

  def arrive!(part, actor: nil)
    return part unless part.ordered?

    part.update!(status: :arrived, arrived_at: Time.current)
    Workshop::Flow.part_arrived(part.case_ticket, part, actor: actor)
    part
  end

  def margin(order)
    items = order.work_order_items.includes(:catalog_item).to_a
    parts = order.part_orders.where.not(status: :cancelled).to_a
    charged = items.sum { |i| i.quantity.to_d * i.unit_cost.to_d }
    cost = parts.sum(&:total_cost) + catalog_cost(items, parts.filter_map(&:catalog_item_id))
    { charged: charged.to_f, cost: cost.to_f, margin: (charged - cost).to_f, percent: percent(charged, cost) }
  end

  # El costo del Catálogo de lo cobrado que no se pidió como refacción (para no contarlo dos veces).
  def catalog_cost(items, ordered_ids)
    items.reject { |i| i.catalog_item_id.in?(ordered_ids) }.sum { |i| i.quantity.to_d * i.catalog_item&.cost.to_d }
  end

  def percent(charged, cost) = charged.positive? ? ((charged - cost) * 100 / charged).round(1).to_f : nil
end
