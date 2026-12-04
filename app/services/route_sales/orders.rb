# frozen_string_literal: true

# Venta en ruta › Pedidos. Un pedido es una cotización (mismas partidas, impuestos y PDF) con order_status:
#   to_fulfill (por surtir) → in_delivery (en reparto) → delivered | partial → (cancelled)
# Se levanta desde «Ruta de hoy» (o Dali): items = [{ catalog_item_id, quantity, unit_price? }] con los impuestos del
# catálogo. Deja la visita como «ordered».
# Sin señal (2026-12-01): el celular lo guarda y lo manda después con client_ref; si llega dos veces, regresa el mismo
# pedido. Se respeta el precio con el que se levantó (unit_price); si ya cambió en el catálogo, queda anotado.
module RouteSales::Orders
  module_function

  # options: visit (RouteVisit), notes, client_ref (el celular: para no duplicar)
  def create!(account, user, contact, items, options = {})
    raise ArgumentError, I18n.t('route_sales.errors.no_items') if items.blank?

    ref = options[:client_ref].to_s.first(64).presence
    existing = ref && account.quotes.find_by(client_ref: ref)
    return existing if existing

    Quote.transaction { build!(account, user, contact, items, options.merge(client_ref: ref)) }
  rescue ActiveRecord::RecordNotUnique
    raise unless ref

    account.quotes.find_by!(client_ref: ref) # llegó dos veces al mismo tiempo (reintento con mala señal)
  end

  def build!(account, user, contact, items, options)
    visit = options[:visit]
    quote = Quotes::Builder.new(account, user).create!({ contact_id: contact.id, notes: options[:notes].presence, assignee_id: user.id })
    items.each_with_index { |item, i| quote.items.create!(line(account, item).merge(account_id: account.id, position: i)) }
    quote.recalculate!
    quote.update!(order_status: 'to_fulfill', route_visit_id: visit&.id, client_ref: options[:client_ref],
                  notes: price_notes(quote, options[:notes]))
    visit&.update!(status: 'ordered', quote_id: quote.id, no_sale_reason: nil)
    quote
  end

  def line(account, item)
    item = item.to_h.with_indifferent_access
    catalog = account.catalog_items.find(item[:catalog_item_id])
    quantity = [item[:quantity].to_f, 0.01].max
    price = item[:unit_price].present? ? item[:unit_price].to_d : catalog.price
    { catalog_item_id: catalog.id, description: catalog.name, kind: catalog.kind, unit: catalog.unit, quantity: quantity,
      unit_price: price, tax_percent: catalog.quote_tax_percent.to_f, tax_rate_id: catalog.effective_tax_rate&.id,
      withholdings: catalog.quote_withholdings, extra_taxes: catalog.quote_extra_taxes }
  end

  # Si se levantó con un precio distinto al de hoy en el catálogo (sin señal, cambió mientras), se anota.
  def price_notes(quote, notes)
    changed = quote.items.includes(:catalog_item).select { |i| i.catalog_item && i.unit_price != i.catalog_item.price }
    return notes.presence unless changed.any?

    [notes.presence, I18n.t('route_sales.price_changed', items: changed.map(&:description).join(', '))].compact.join("\n")
  end

  def cancel!(quote)
    raise ArgumentError, I18n.t('route_sales.errors.not_cancellable') unless quote.order_status == 'to_fulfill'

    quote.update!(order_status: 'cancelled')
  end
end
