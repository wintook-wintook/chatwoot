# frozen_string_literal: true

# Plan-Organizador-Sectores F1.4 (C-COMPRAS) — lo que se le pide al proveedor para cumplir una venta (oportunidad),
# con las mismas «refacciones pedidas» del taller (PartOrder): descripción o producto, cantidad, proveedor, costo y
# fecha estimada. Al llegar se le avisa al cliente y queda la tarea de entregarlo o instalarlo al responsable.
# El margen: lo vendido sin impuestos en la cotización ganada (subtotal − descuento) − lo que costaron los pedidos.
# El taller sigue con lo suyo (Workshop::Parts, su capacidad «workshop»).
#
#   Purchases::Orders.panel(opportunity)        { parts:, quote:, sold:, cost:, margin:, percent: }
#   Purchases::Orders.arrive!(part, actor: u)   llegó: aviso al cliente + tarea de entrega
module Purchases::Orders
  module_function

  def panel(ticket)
    parts = ticket.part_orders.includes(:delivery_task).order(:created_at, :id).to_a
    cost = parts.reject(&:cancelled?).sum(&:total_cost)
    { parts: parts.map { |p| part_json(p) }, cost: cost.to_f }.merge(sale(won_quote(ticket), cost))
  end

  # Lo vendido sin impuestos en la cotización ganada y el margen (sin cotización ganada, sin margen).
  def sale(quote, cost)
    return { quote: nil, sold: nil, margin: nil, percent: nil } unless quote

    sold = quote.subtotal.to_d - quote.discount_total.to_d
    { quote: { id: quote.id, folio: quote.folio, sold: sold.to_f }, sold: sold.to_f, margin: (sold - cost).to_f,
      percent: percent(sold, cost) }
  end

  def won_quote(ticket)
    Quote.where(account_id: ticket.account_id, status: :won)
         .where('opportunity_id = :id OR origin_ticket_id = :id', id: ticket.id).order(decided_at: :desc, id: :desc).first
  end

  def part_json(part)
    { id: part.id, description: part.description, catalog_item_id: part.catalog_item_id, quantity: part.quantity.to_f,
      supplier: part.supplier, unit_cost: part.unit_cost&.to_f, total_cost: part.total_cost.to_f, expected_on: part.expected_on,
      status: part.status, arrived_at: part.arrived_at, customer_notified_at: part.customer_notified_at,
      delivery_task: part.delivery_task && { id: part.delivery_task.id, title: part.delivery_task.title,
                                             status: part.delivery_task.status } }
  end

  def percent(sold, cost) = sold.positive? ? ((sold - cost) * 100 / sold).round(1).to_f : nil

  def arrive!(part, actor: nil)
    return part unless part.ordered?

    ticket = part.case_ticket
    result = notify(ticket, part, actor)
    task = delivery_task!(ticket, part, actor, result)
    part.update!(status: :arrived, arrived_at: Time.current, delivery_task: task,
                 customer_notified_at: result == :sent ? Time.current : nil)
    part
  end

  def notify(ticket, part, actor)
    text = I18n.with_locale(ticket.account.locale.presence || I18n.default_locale) do
      I18n.t('purchases.notice', name: ticket.notify_contact&.name.to_s.split.first.to_s, item: part.description)
    end
    CustomerNotice.new(ticket.account, ticket.notify_contact, sender: actor || ticket.assignee).deliver(text)
  end

  def delivery_task!(ticket, part, actor, result)
    I18n.with_locale(ticket.account.locale.presence || I18n.default_locale) do
      CaseTask.create!(account: ticket.account, case_ticket: ticket, assignee: ticket.assignee || actor,
                       contact_id: ticket.contact_id, organization_id: ticket.organization_id,
                       title: I18n.t('purchases.delivery_task', item: part.description).first(255),
                       due_at: 1.day.from_now.change(hour: 10),
                       description: I18n.t("purchases.notice_result.#{result}"))
    end
  end
end
