# frozen_string_literal: true

# Plan-Venta-Unidades U1 — Inventario de unidades › Descargar, de un tipo de unidad a la vez (Excel o CSV).
#
# Columnas: clave, titulo, estado, precio, moneda, <location_label del tipo>, liga_mapa, descripcion y una por cada
# campo del tipo, con su nombre tal cual («Marca», «Año», «m²»). Sin unidades da la plantilla vacía para llenar. Lo lee de
# regreso UnitSales::Import (2026-12-17), que también entiende el archivo propio de la empresa.
#
#   estado: disponible · apartado · vendido · no disponible (vacío = disponible al crear)
class UnitSales::Csv
  require 'csv'

  STATUSES = { 'disponible' => 'available', 'apartado' => 'reserved', 'vendido' => 'sold',
               'no disponible' => 'unavailable' }.freeze

  def initialize(account, unit_type)
    @account = account
    @type = unit_type
  end

  def headers
    ['Clave', 'Título', 'Estado', 'Precio', 'Moneda', @type.location_label, 'Liga mapa', 'Descripción'] +
      @type.fields.pluck('label')
  end

  def export = CSV.generate { |csv| table.each { |row| csv << row } }

  def xlsx = Bi::XlsxWriter.new.sheet(@type.plural_name, table).to_s

  private

  def table = [headers] + units.map { |unit| row_for(unit) }

  def units = InventoryUnit.where(account_id: @account.id, unit_type_id: @type.id).ordered

  def amount(price) = price && (price == price.truncate ? price.to_i : price.to_f)

  def row_for(unit)
    [unit.code, unit.custom_title, STATUSES.key(unit.status), amount(unit.price), unit.currency, unit.location,
     unit.map_url, unit.description] + @type.fields.map { |field| unit.values.to_h[field['key']] }
  end
end
