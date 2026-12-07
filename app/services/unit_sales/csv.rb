# frozen_string_literal: true

# Plan-Venta-Unidades U1 — Inventario de unidades › Exportar / Importar CSV, de un tipo de unidad a la vez.
#
# Columnas: clave, titulo, estado, precio, moneda, <location_label del tipo>, liga_mapa, descripcion y una por cada
# campo del tipo, con su nombre tal cual («Marca», «Año», «m²»). «Exportar» sin unidades da la plantilla vacía para
# llenar. Al importar se actualiza por clave (si no hay clave, siempre se crea); lo vacío deja lo que tenía; cada
# renglón con error se reporta y los buenos se guardan. Los nombres de columna se comparan sin acentos ni mayúsculas.
#
#   estado: disponible · apartado · vendido · no disponible (vacío = disponible al crear)
class UnitSales::Csv
  require 'csv'

  BASE = { 'clave' => :code, 'titulo' => :custom_title, 'estado' => :status, 'precio' => :price, 'moneda' => :currency,
           'liga_mapa' => :map_url, 'descripcion' => :description }.freeze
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

  def export
    CSV.generate do |csv|
      csv << headers
      units.find_each { |unit| csv << row_for(unit) }
    end
  end

  def import(text, user: nil)
    result = { created: 0, updated: 0, errors: [] }
    table = CSV.parse(text.to_s.dup.force_encoding('UTF-8').delete_prefix("\uFEFF"), headers: true)
    table.each.with_index(2) do |raw, line|
      created = import_row(normalize_keys(raw.to_h), user)
      result[created ? :created : :updated] += 1
    rescue ArgumentError, ActiveRecord::RecordInvalid => e
      result[:errors] << { line: line, error: e.message }
    end
    result
  end

  def self.key(text) = I18n.transliterate(text.to_s).downcase.gsub(/[^a-z0-9²]+/, ' ').squish

  private

  def units = InventoryUnit.where(account_id: @account.id, unit_type_id: @type.id).ordered

  def row_for(unit)
    [unit.code, unit.custom_title, STATUSES.key(unit.status), unit.price&.to_s('F'), unit.currency, unit.location,
     unit.map_url, unit.description] + @type.fields.map { |field| unit.values.to_h[field['key']] }
  end

  def normalize_keys(hash) = hash.transform_keys { |key| self.class.key(key) }.transform_values { |v| v.to_s.strip }

  def import_row(row, user)
    code = row['clave'].presence
    unit = (code && InventoryUnit.find_by(account_id: @account.id, code: code)) ||
           InventoryUnit.new(account_id: @account.id, unit_type: @type, created_by: user)
    raise ArgumentError, "La clave #{code} es de otro tipo de unidad" if unit.persisted? && unit.unit_type_id != @type.id

    created = unit.new_record?
    unit.assign_attributes(base_attributes(row))
    unit.values = unit.values.to_h.merge(field_values(row))
    unit.save!
    created
  end

  def base_attributes(row)
    attrs = BASE.each_with_object({}) do |(column, attr), result|
      value = row[self.class.key(column)]
      result[attr] = value if value.present?
    end
    location = row[self.class.key(@type.location_label)]
    attrs[:location] = location if location.present?
    cast(attrs)
  end

  def cast(attrs)
    attrs[:status] = status(attrs[:status]) if attrs[:status]
    attrs[:price] = price(attrs[:price]) if attrs[:price]
    attrs[:currency] = attrs[:currency].upcase if attrs[:currency]
    attrs
  end

  def field_values(row)
    @type.fields.each_with_object({}) do |field, result|
      value = row[self.class.key(field['label'])]
      result[field['key']] = value if value.present?
    end
  end

  def status(text)
    STATUSES[self.class.key(text)] || raise(ArgumentError, "Estado «#{text}» no válido (disponible, apartado, vendido o no disponible)")
  end

  def price(text)
    value = UnitSales::Values.number(text)
    raise ArgumentError, "Precio «#{text}» no es un número" if value.nil?

    value
  end
end
