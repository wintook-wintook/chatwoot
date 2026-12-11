# Productos y servicios › Exportar / Importar CSV (2026-12-03): las mismas columnas en los dos sentidos, en el orden
# del formulario. «precio» y «moneda» son los de la lista predeterminada; cada otra lista de precios tiene su
# columna «precio <lista>». El costo solo viaja con «Ver montos».
module CatalogItems::CsvFields
  GENERAL = %w[clave nombre descripcion inventariable unidad categoria duracion_min estatus fecha_suspension
               motivo_suspension notas precio moneda precio_con_impuesto precio_variable].freeze
  REST = %w[impuesto impuestos_adicionales retenciones clave_sat costo unidad_compra contenido_unidad_compra peso_unidad
            componentes].freeze
  STATUSES = { 'activo' => 'active', 'baja' => 'inactive', 'compras_suspendidas' => 'purchases_suspended',
               'ventas_suspendidas' => 'sales_suspended', 'suspendido' => 'suspended' }.freeze
  TEXT = { 'clave' => :sku, 'nombre' => :name, 'descripcion' => :description, 'unidad' => :unit, 'categoria' => :category,
           'motivo_suspension' => :suspension_reason, 'notas' => :notes, 'clave_sat' => :sat_code,
           'unidad_compra' => :purchase_unit }.freeze
  NUMBERS = { 'duracion_min' => :duration_minutes, 'contenido_unidad_compra' => :purchase_unit_content,
              'peso_unidad' => :unit_weight }.freeze
  LIST_PREFIX = 'precio '.freeze

  module_function

  # Las listas que no son la predeterminada, cada una con su columna.
  def other_lists(account)
    default_id = CatalogPriceLists.default_for(account).id
    CrmLookup.where(account_id: account.id, kind: :price_list).where.not(id: default_id).ordered.to_a
  end

  def columns(lists) = GENERAL + lists.map { |list| "#{LIST_PREFIX}#{list.name}" } + REST

  def si_no(value) = value ? 'si' : 'no'

  def row(item, lists, show_cost)
    values = general_values(item).merge(rest_values(item, show_cost), list_values(item, lists))
    TEXT.each { |column, field| values[column] = item[field] }
    NUMBERS.each { |column, field| values[column] = item[field]&.to_s }
    columns(lists).map { |column| values[column] }
  end

  def list_values(item, lists)
    prices = item.list_prices.index_by(&:price_list_id)
    lists.to_h { |list| ["#{LIST_PREFIX}#{list.name}", prices[list.id]&.price&.to_s('F')] }
  end

  def general_values(item)
    { 'inventariable' => si_no(item.is_stockable), 'estatus' => STATUSES.key(item.status),
      'fecha_suspension' => item.suspended_on&.iso8601, 'precio' => item.price.to_s('F'), 'moneda' => item.currency,
      'precio_con_impuesto' => si_no(item.price_includes_tax), 'precio_variable' => si_no(item.variable_price) }
  end

  def rest_values(item, show_cost)
    { 'impuesto' => item.tax_rate&.name, 'impuestos_adicionales' => item.extra_tax_rates.map(&:name).join('; '),
      'retenciones' => item.withholding_rates.map(&:name).join('; '), 'costo' => show_cost ? item.cost&.to_s('F') : nil,
      'componentes' => item.kit_components.map { |part| component_text(part) }.join('; ') }
  end

  # «FIL-01 x2» (la clave o, sin ella, el nombre).
  def component_text(part)
    "#{part.component.sku.presence || part.component.name} x#{part.quantity.to_s('F').delete_suffix('.0')}"
  end
end
