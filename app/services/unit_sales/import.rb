# frozen_string_literal: true

# Inventario de unidades — importar un archivo de Excel o CSV de un tipo de unidad (2026-12-17; antes en UnitSales::Csv).
#
#   import = UnitSales::Import.new(account, tipo, texto, user: user, mapping: { '0' => 'code' })
#   import.preview → qué columnas reconoció, cuántas entrarían y los avisos, sin guardar nada
#   import.call    → { created:, updated:, skipped:, errors: [{ line:, error: }], warnings: [{ line:, error: }] }
#
# Con Clave que ya existe se actualiza; sin ella se crea. Lo vacío deja lo que tenía. Un renglón sin datos nunca crea una
# unidad en blanco (skipped). Cada renglón con error se reporta y los buenos se guardan.
class UnitSales::Import
  Invalid = UnitSales::SheetFile::Invalid
  NO_COLUMNS = 'No reconocí ninguna columna. El primer renglón debe llevar los títulos (Clave, Precio, Marca…): descarga el archivo ' \
               'de ejemplo y compáralo.'
  # Con solo esto no hay nada que vender: no se crea.
  NOT_ENOUGH = %i[code status currency].freeze

  def initialize(account, type, data, user: nil, mapping: nil)
    @account = account
    @type = type
    @user = user
    @columns = UnitSales::ImportColumns.new(type, UnitSales::SheetFile.new(data).rows, mapping: mapping)
    raise Invalid, NO_COLUMNS unless @columns.header_row
  end

  def preview
    result = run { |unit| raise ActiveRecord::RecordInvalid, unit unless unit.valid? }
    result.merge(columns: @columns.list, targets: @columns.targets, rows: @columns.body.size)
  end

  def call = run(&:save!)

  private

  def run(&)
    @seen = {}
    result = { created: 0, updated: 0, skipped: 0, errors: [], warnings: [] }
    @columns.body.each do |line, cells|
      outcome = import_row(line, cells, result[:warnings], &)
      result[outcome] += 1
    rescue ArgumentError, ActiveRecord::RecordInvalid => e
      result[:errors] << { line: line, error: e.message }
    end
    result
  end

  def import_row(line, cells, warnings)
    row = @columns.mapping.to_h { |index, target| [target, cells[index].to_s.strip] }.compact_blank
    attrs = base_attributes(row)
    values = field_values(row)
    unit = unit_for(attrs[:code])
    created = unit.new_record?
    return :skipped if created && blank_unit?(attrs, values)

    attrs.delete(:code) unless created # «a1» encuentra «A1»: se queda como estaba
    unit.assign_attributes(attrs.merge(values: unit.values.to_h.merge(values)))
    yield unit
    lost_values(line, values, unit, warnings)
    first_time?(attrs[:code]) && created ? :created : :updated
  end

  def blank_unit?(attrs, values) = values.empty? && attrs.except(*NOT_ENOUGH).empty?

  # La misma clave dos veces en el archivo: la segunda actualiza a la primera (también al contar en preview).
  def first_time?(code)
    key = code.to_s.downcase
    return true if key.blank?

    !@seen.key?(key).tap { @seen[key] = true }
  end

  def unit_for(code)
    unit = (units.where('LOWER(code) = ?', code.downcase).first if code) ||
           InventoryUnit.new(account: @account, unit_type: @type, created_by: @user)
    raise ArgumentError, "La clave #{code} es de otro tipo de unidad" if unit.persisted? && unit.unit_type_id != @type.id

    unit
  end

  def units = InventoryUnit.where(account_id: @account.id)

  def base_attributes(row)
    attrs = row.slice(*UnitSales::ImportColumns::BASE.keys).symbolize_keys
    attrs[:code] = attrs[:code].squish if attrs[:code]
    attrs[:status] = status(attrs[:status]) if attrs[:status]
    attrs[:price] = price(attrs[:price]) if attrs[:price]
    attrs[:currency] = attrs[:currency].upcase if attrs[:currency]
    attrs
  end

  def field_values(row)
    row.select { |target, _| target.start_with?('f:') }.transform_keys { |target| target.delete_prefix('f:') }
  end

  # «abc» en un campo de número no se guarda: se avisa.
  def lost_values(line, values, unit, warnings)
    values.each do |key, value|
      next unless unit.values.to_h[key].nil?

      warnings << { line: line, error: "«#{value.truncate(40)}» no es un número: #{@type.field(key)['label']} quedó vacío" }
    end
  end

  def status(text)
    UnitSales::Csv::STATUSES[UnitSales::ImportColumns.plain(text)] ||
      raise(ArgumentError, "Estado «#{text}» no válido (disponible, apartado, vendido o no disponible)")
  end

  def price(text)
    UnitSales::Values.number(text) || raise(ArgumentError, "Precio «#{text}» no es un número")
  end
end
