# Productos y servicios › Importar CSV: las columnas de CatalogItems::CsvFields (las mismas que da «Exportar»).
# Se actualiza por clave o, sin clave, por nombre; si no existe, se crea. Lo vacío (o la columna que no viene) deja lo
# que tenía. Los archivos viejos con «tipo» y «activo» se siguen entendiendo. Cada renglón con error se reporta y los
# buenos se guardan.
#   precio / moneda: la lista predeterminada · «precio <lista>»: el precio en esa lista (con la moneda del producto)
#   impuestos_adicionales y retenciones: por nombre o %, separados por «;» · componentes: «CLAVE x2; OTRA x1» (kit)
class CatalogItems::CsvImport
  F = CatalogItems::CsvFields

  def initialize(account, show_cost:)
    @account = account
    @show_cost = show_cost
    @lists = F.other_lists(account)
  end

  def call(table)
    result = { created: 0, updated: 0, errors: [] }
    table.each.with_index(2) do |raw, line|
      row = raw.to_h.transform_keys { |key| key.to_s.strip.downcase }.transform_values { |v| v.to_s.strip }
      result[import_row(row) ? :created : :updated] += 1
    rescue ArgumentError, ActiveRecord::RecordInvalid, ActiveRecord::RecordNotSaved => e
      result[:errors] << { line: line, error: e.message }
    end
    result
  end

  private

  def import_row(row)
    item = find_item(row) || @account.catalog_items.new(price: 0)
    created = item.new_record?
    CatalogItem.transaction do
      item.assign_attributes(CatalogItems::CsvRow.new(@account, row, show_cost: @show_cost).attributes)
      item.save!
      save_list_prices(item, row)
      save_components(item, row['componentes'])
    end
    created
  end

  def find_item(row)
    return @account.catalog_items.find_by(sku: row['clave']) if row['clave'].present?

    @account.catalog_items.find_by('LOWER(name) = ?', row['nombre'].to_s.downcase)
  end

  # «precio Mayoreo»: el precio de esa lista; vacío no toca.
  def save_list_prices(item, row)
    @lists.each do |list|
      raw = row["#{F::LIST_PREFIX}#{list.name}".downcase]
      next if raw.blank?

      price = item.list_prices.find_or_initialize_by(price_list_id: list.id)
      price.update!(account_id: item.account_id, price: CatalogItems::CsvRow.money(raw, 'precio'), currency_id: item.currency_id,
                    currency: item.currency)
    end
  end

  # «FIL-01 x2; ACE-5 x1»: reemplaza los componentes y lo deja como kit.
  def save_components(item, value)
    return if value.blank?

    parts = value.split(';').map(&:strip).compact_blank.map { |part| component(part) }
    item.update!(is_kit: true)
    item.kit_components.destroy_all
    parts.each_with_index do |(component, quantity), index|
      item.kit_components.create!(account_id: item.account_id, component: component, quantity: quantity, position: index)
    end
  end

  def component(text)
    key, quantity = text.match(/\A(.+?)\s*(?:x\s*(\d+(?:\.\d+)?))?\z/i)&.captures
    found = @account.catalog_items.find_by(sku: key) || @account.catalog_items.find_by('LOWER(name) = ?', key.to_s.downcase)
    raise ArgumentError, I18n.t('catalog_items.import.component_not_found', value: key) unless found

    [found, (quantity || 1).to_d]
  end
end
