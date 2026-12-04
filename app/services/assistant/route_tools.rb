# frozen_string_literal: true

# Asistente (Dali) — Venta en ruta (capacidad :route_sales):
#   route_today          los clientes de la ruta de hoy del usuario y cómo va cada visita
#   propose_route_order  «pedido para Abarrotes López: 10 cajas de agua» → tarjeta para confirmar; al confirmar
#                        se levanta el pedido (RouteSales::Orders) y la visita queda «con pedido»
#   propose_no_sale      «López no compró, tenía producto» → la visita queda «no compró» con su motivo
# Se incluye en Assistant::Tools; lo confirmado lo hace Assistant::RouteRunner.
module Assistant::RouteTools
  ROUTE_READ_TOOLS = %w[route_today].freeze
  ROUTE_PROPOSAL_TOOLS = %w[propose_route_order propose_no_sale].freeze

  def tool_route_today(_args)
    return capability_off_hint(:route_sales) unless @account.capability?(:route_sales)
    return { error: 'Tu rol no tiene Venta en ruta.' } unless route_role?

    rows = RouteSales::Day.new(@account, @user, Time.current.in_time_zone(@zone).to_date).call
    { clients: rows, pending: rows.count { |r| r[:status] == 'pending' }, page: 'Ventas › Venta en ruta › Ruta de hoy' }
  end

  def prepare_route_order(args)
    route_sales_ready!
    contact = contacts.find(args['contact_id'])
    items = quote_items(args['items'])
    missing = items.select { |i| i['catalog_item_id'].blank? }.pluck('description')
    raise ArgumentError, "No encontré en el catálogo: #{missing.join(', ')}. Pregunta cuál producto es." if missing.any?

    payload = { 'contact_id' => contact.id, 'items' => items.map { |i| i.slice('catalog_item_id', 'quantity') },
                'notes' => args['notes'].to_s }
    [payload, quote_labels(contact, items, quote_settings.default_currency, nil, false)]
  end

  def prepare_no_sale(args)
    route_sales_ready!
    contact = contacts.find(args['contact_id'])
    reason = RouteVisit::NO_SALE_REASONS.include?(args['reason']) ? args['reason'] : 'other'
    [{ 'contact_id' => contact.id, 'reason' => reason },
     { 'rows' => [['CLIENT', contact.name], ['REASON', I18n.t("route_sales.no_sale.#{reason}")]] }]
  end

  private

  def route_sales_ready!
    raise ArgumentError, capability_off_hint(:route_sales)[:hint] unless @account.capability?(:route_sales)
    raise ArgumentError, 'Tu rol no tiene Venta en ruta.' unless route_role?
  end

  # Ve Ventas y no es Distribuidor (en pantalla Ruta de hoy no es parte de lo suyo).
  def route_role? = @grant.allowed?(:sales) && !@grant.distributor?

  public :route_sales_ready! # también lo revisa RouteRunner al confirmar
end
