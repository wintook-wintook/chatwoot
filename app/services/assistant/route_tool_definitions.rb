# frozen_string_literal: true

# Asistente (Dali) — Venta en ruta. Lo que hace vive en Assistant::RouteTools.
module Assistant::RouteToolDefinitions
  D = Assistant::ToolDefinitions

  ALL = [
    D.fn('route_today', 'Ruta de hoy del vendedor (Venta en ruta): sus clientes del día en orden y si ya tienen pedido, ' \
                        'no compraron o faltan. Úsala con «¿qué clientes me faltan?», «¿cómo va mi ruta?».', {}),
    D.fn('propose_route_order', 'Levanta un PEDIDO de venta en ruta (no una cotización): «pedido para Abarrotes López: 10 ' \
                                'cajas de agua y 5 de refresco». Busca antes al cliente (search) y los productos (search_catalog).',
         { contact_id: D.int('Id del contacto'),
           items: { type: 'array', items: { type: 'object', properties: { catalog_item_id: D.int('Id del producto'),
                                                                          description: D.str('Producto como lo dijo'),
                                                                          quantity: { type: 'number' } } } },
           notes: D.str('Nota del pedido') }, %w[contact_id items]),
    D.fn('propose_no_sale', 'Registra que un cliente de la ruta NO compró hoy, con el motivo.',
         { contact_id: D.int('Id del contacto'),
           reason: { type: 'string', enum: RouteVisit::NO_SALE_REASONS, description: 'closed cerrado · has_stock tiene producto · ' \
                                                                                     'not_there no estaba · no_money sin dinero · other' } },
         %w[contact_id reason])
  ].freeze
end
