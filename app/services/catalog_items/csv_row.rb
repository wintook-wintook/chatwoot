# Productos y servicios › Importar CSV: los campos del producto que trae un renglón (solo los que vienen con valor).
class CatalogItems::CsvRow
  F = CatalogItems::CsvFields
  YES = %w[si sí s yes y true 1 x].freeze

  def self.money(raw, column)
    clean = raw.to_s.delete('$, ')
    return clean.to_d if clean.match?(/\A\d+(\.\d+)?\z/)

    raise ArgumentError, I18n.t('catalog_items.import.invalid', column: column, value: raw)
  end

  def initialize(account, row, show_cost:)
    @account = account
    @row = row
    @show_cost = show_cost
  end

  def attributes
    attrs = F::TEXT.to_h { |column, field| [field, value(column)] }
    F::NUMBERS.each { |column, field| attrs[field] = number(column) }
    attrs.merge(price_attributes, kind_attributes, status_attributes, tax_attributes).compact
  end

  private

  def value(column) = @row[column].presence
  def yes?(column) = value(column) && YES.include?(value(column).downcase)

  def number(column)
    value(column) && self.class.money(value(column), column)
  end

  def price_attributes
    { price: value('precio') && self.class.money(value('precio'), 'precio'), currency: value('moneda')&.upcase,
      price_includes_tax: value('precio_con_impuesto') && yes?('precio_con_impuesto'),
      variable_price: value('precio_variable') && yes?('precio_variable'), # Quotes::PriceGuard
      cost: @show_cost && value('costo') ? self.class.money(value('costo'), 'costo') : nil }
  end

  # «inventariable» manda; un archivo viejo con «tipo» (servicio, producto, refacción) también se entiende.
  def kind_attributes
    return { is_stockable: yes?('inventariable') || false } if value('inventariable')
    return {} unless value('tipo')

    kind = CatalogItem.kind_from(value('tipo')) || raise(ArgumentError, invalid('tipo'))
    { kind: kind }
  end

  # «estatus» manda; un archivo viejo con «activo» (si/no) también se entiende.
  def status_attributes
    attrs = { suspended_on: date('fecha_suspension') }
    if value('estatus')
      attrs[:status] = F::STATUSES[value('estatus').downcase.tr(' ', '_')] || raise(ArgumentError, invalid('estatus'))
    elsif value('activo')
      attrs[:status] = yes?('activo') ? 'active' : 'inactive'
    end
    attrs
  end

  def tax_attributes
    rates = @account.tax_rates
    attrs = {}
    attrs[:tax_rate_id] = (rates.matching(value('impuesto')) || raise(ArgumentError, invalid('impuesto'))).id if value('impuesto')
    attrs[:withholding_rate_ids] = rates.withholding_ids_for(value('retenciones')) if value('retenciones')
    attrs[:extra_tax_rate_ids] = extra_taxes(rates) if value('impuestos_adicionales')
    attrs
  end

  def extra_taxes(rates)
    value('impuestos_adicionales').split(';').map(&:strip).compact_blank.map do |name|
      rates.matching(name)&.id || raise(ArgumentError, I18n.t('catalog_items.import.invalid', column: 'impuestos_adicionales',
                                                                                              value: name))
    end
  end

  def date(column)
    raw = value(column)
    return unless raw

    Date.strptime(raw, raw.include?('/') ? '%d/%m/%Y' : '%Y-%m-%d')
  rescue Date::Error
    raise ArgumentError, invalid(column)
  end

  def invalid(column) = I18n.t('catalog_items.import.invalid', column: column, value: value(column))
end
