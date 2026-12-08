# frozen_string_literal: true

# Asistente (Dali) — el taller platicando (Plan-Servicio-Taller-Equipos T7):
#
#   find_equipment(identifier)    → el equipo por sus placas, número económico o serie: dueño, tipo, última lectura, la
#                                   orden abierta (etapa, fecha promesa, refacciones que espera) y sus últimas órdenes
#                                   («¿qué le hicimos al ABC-123?»)
#   workshop_orders(filter, min_days) → órdenes de taller abiertas: todas, esperando refacción, esperando autorización,
#                                   vencidas (pasó la fecha promesa) o listas para entregar, con días en la etapa
#                                   («¿qué equipos llevan más de 3 días esperando refacción?»)
# Solo lee; las órdenes son las que el usuario ve (cases). Se incluye en Assistant::Tools.
module Assistant::WorkshopTools
  WORKSHOP_READ_TOOLS = %w[find_equipment workshop_orders].freeze
  WORKSHOP_FILTERS = {
    'waiting_parts' => %w[waiting_on_third_party waiting_on_internal], 'waiting_authorization' => %w[waiting_on_customer],
    'ready' => %w[resolved]
  }.freeze
  WORKSHOP_HISTORY = 5

  def tool_find_equipment(args)
    return capability_off_hint(:equipment) unless @account.capability?(:equipment)
    return { error: 'Tu rol no ve Clientes ni casos.' } unless @grant.allowed?(:clients) || @grant.case_area_allowed?

    asset, orders = visible_asset(args['identifier'])
    return { found: false, hint: 'No hay un equipo con ese identificador; prueba con search (nombre del cliente).' } unless asset

    open = orders.where.not(status: %w[closed cancelled]).first
    equipment_ref(asset).merge(open_order: open && workshop_order_row(open),
                               history: orders.limit(WORKSHOP_HISTORY).map { |o| history_ref(o) }, **internal_ref(asset))
  end

  # Solo un equipo de un cliente que ve o con órdenes que ve (2026-12-04, como la pantalla) → [equipo, sus órdenes].
  def visible_asset(identifier)
    asset = CustomerAsset.find_by_identifier(@account, identifier)
    return [nil, nil] unless asset

    orders = cases.where(customer_asset_id: asset.id).includes(:case_type, :case_type_column, :assignee).order(created_at: :desc)
    owner_seen = contacts.exists?(asset.contact_id ? { id: asset.contact_id } : { organization_id: asset.organization_id })
    return [asset, orders] if owner_seen || orders.exists?

    [nil, nil]
  end

  # «Taller de uso interno»: si es de tu empresa, lo que lleva gastado («¿cuánto llevamos gastado en la grúa 3?»).
  def internal_ref(asset)
    return {} unless @account.capability?(:workshop_internal) && @account.internal_org_ids.include?(asset.organization_id)

    { internal_use: true, spent: Workshop::InternalCost.call(@account, [asset.id])[asset.id] || { total: 0, orders: 0 } }
  end

  def tool_workshop_orders(args)
    return capability_off_hint(:workshop) unless @account.capability?(:workshop)

    rows = workshop_rows(args).select { |r| r[:days_in_stage] >= args['min_days'].to_i }
    { orders: rows.first(Assistant::Tools::LIST_LIMIT * 2), total: rows.size }
  end

  def workshop_rows(args)
    scope = workshop_filter(cases.where.not(status: %w[closed cancelled]).where(case_type_id: workshop_type_ids), args['filter'].to_s)
    orders = scope.includes(:case_type, :case_type_column, :assignee, customer_asset: :equipment_type).order(:due_at).limit(50).to_a
    cards = Workshop::Board.cards(orders)
    orders.map { |o| workshop_order_row(o, cards[o.id]) }
  end

  private

  def equipment_ref(asset)
    type = asset.equipment_type
    { found: true, equipment: asset.display_name, identifier: asset.identifier, type: type&.name, owner: asset.client_name,
      contact_id: asset.contact_id, meter: asset.meter_value&.to_f, meter_unit: type&.meter_unit }
  end

  def history_ref(order) = { folio: order.folio, title: order.title, status: order.status, created_at: local(order.created_at) }

  def workshop_type_ids = @account.case_types.where(case_class: :work_order).select(&:workshop?).map(&:id)

  def workshop_filter(scope, filter)
    return scope.where(status: WORKSHOP_FILTERS[filter]) if WORKSHOP_FILTERS.key?(filter)
    return scope.where(due_at: ...Time.current) if filter == 'overdue'

    scope
  end

  def workshop_order_row(order, card = nil)
    card ||= Workshop::Board.cards([order])[order.id] || {}
    { id: order.id, folio: order.folio, title: order.title, stage: order.current_stage_column&.label,
      equipment: card[:equipment], identifier: card[:identifier], technician: card[:technician],
      promised_at: local(order.due_at), overdue: card[:overdue], days_in_stage: card[:days_in_stage].to_i,
      waiting_parts: card[:pending_parts], warranty_claim: card[:warranty_claim] }
  end
end
