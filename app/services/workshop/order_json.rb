# Plan-Servicio-Taller-Equipos — el panel «Taller» de una orden (CaseWorkshopsController, PartOrdersController):
#   equipment   el equipo con su tipo, identificador, campos y última lectura
#   words       las palabras del tipo (equipo, identificador, técnico, medidor)
#   reception   la hoja de recepción con cada punto y su respuesta, la falla, la firma y las fotos
#   readings    las últimas lecturas del medidor
#   parts       refacciones pedidas · margin  cobrado, costo y margen
#   warranty    la garantía que dejó al entregarse · warranty_of  la orden de la que es garantía
class Workshop::OrderJson
  READINGS = 10

  def initialize(order)
    @order = order
    @asset = order.customer_asset
  end

  def call
    { workshop: @order.workshop?, equipment: equipment, words: @asset&.equipment_type&.words, reception: reception,
      readings: readings, parts: parts, pending_parts: Workshop::Parts.pending_text(@order),
      margin: Workshop::Parts.margin(@order), promised_at: @order.due_at, promise_overdue: @order.promise_overdue?,
      warranty: @order.warranty, warranty_of: warranty_of }
  end

  private

  def equipment
    return nil unless @asset

    type = @asset.equipment_type
    { id: @asset.id, name: @asset.name, display_name: @asset.display_name, identifier: @asset.identifier,
      brand: @asset.brand, model: @asset.model, fields: field_rows(type), meter_value: @asset.meter_value&.to_f,
      meter_unit: type&.meter_unit, meter_read_at: @asset.meter_read_at, type: type&.name,
      orders_count: @asset.case_tickets.count }
  end

  def field_rows(type)
    (type&.fields || []).filter_map do |field|
      value = @asset.fields.to_h[field['key']]
      { label: field['label'], value: value } if value.present?
    end
  end

  def reception
    rec = @order.equipment_reception
    return nil unless rec

    { id: rec.id, sheet: rec.sheet, reported_fault: rec.reported_fault, meter_value: rec.meter_value&.to_f,
      signature: rec.signature, signed_by: rec.signed_by, received_by: rec.user&.name, created_at: rec.created_at,
      photos: rec.photos.map { |photo| Rails.application.routes.url_helpers.rails_blob_url(photo, only_path: true) } }
  end

  def readings
    return [] unless @asset

    @asset.equipment_readings.recent_first.limit(READINGS).map do |r|
      { id: r.id, value: r.value.to_f, read_at: r.read_at, source: r.source, case_ticket_id: r.case_ticket_id }
    end
  end

  def parts
    @order.part_orders.order(:created_at, :id).map do |p|
      { id: p.id, description: p.description, quantity: p.quantity.to_f, supplier: p.supplier, unit_cost: p.unit_cost&.to_f,
        expected_on: p.expected_on, status: p.status, arrived_at: p.arrived_at, catalog_item_id: p.catalog_item_id }
    end
  end

  def warranty_of
    id = @order.warranty_of_id
    order = id && @order.account.case_tickets.find_by(id: id)
    order && { id: order.id, folio: order.folio, title: order.title, warranty: order.warranty }
  end
end
