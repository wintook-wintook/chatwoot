# Cotizaciones › Formatos — las columnas de las partidas de Quotes::Document: cuáles se ven y en qué orden
# (items.columns / items.order de QuoteFormat), su encabezado y lo que sale en las columnas calculadas (Quotes::Formula).
module Quotes::DocumentColumns
  RIGHT_COLUMNS = %w[quantity price amount discount tax total].freeze # las de números, a la derecha
  PUBLIC_LABELS = %w[description quantity discount total].freeze # su nombre está en public_quotes.columns

  # Las que se ven, en su orden (QuoteFormat::ITEM_COLUMNS y las calculadas custom_N).
  def item_columns = columns
  def custom_columns = @custom_columns ||= @format.custom_columns
  def column_right?(key) = RIGHT_COLUMNS.include?(key) || key.start_with?('custom_')

  # El nombre propio del formato (items.labels) o el de siempre.
  def column_label(key)
    return custom_label(key) if key.start_with?('custom_')

    config.dig('items', 'labels', key).presence || default_column_label(key)
  end

  def default_column_label(key, with_tax: prices_with_tax?)
    return '' if key == 'image'
    return I18n.t(with_tax ? 'quote_formats.columns.price_with_tax' : 'public_quotes.columns.price') if key == 'price'

    I18n.t(PUBLIC_LABELS.include?(key) ? "public_quotes.columns.#{key}" : "quote_formats.columns.#{key}")
  end

  # Un renglón del recuadro de totales (QuoteFormat::TOTAL_LABELS): el nombre propio (totals.labels) o el de siempre.
  def total_label(key) = config.dig('totals', 'labels', key).presence || I18n.t(QuoteFormat::TOTAL_LABELS.fetch(key))

  def custom_label(key) = custom_columns.find { |column| column['key'] == key }&.dig('label').to_s

  private

  # Lo que sale en cada columna calculada (ya con su formato), por su clave; «—» si la fórmula está mal o divide entre 0.
  def custom_values(item, catalog)
    return {} if custom_columns.empty?

    values = formula_values(item, catalog)
    custom_columns.to_h do |column|
      next [column['key'], '—'] if hide_cost? && column['formula'].to_s.match?(/\bcosto\b/i)

      result = Quotes::Formula.parse(column['formula']).call(values) unless column['error']
      [column['key'], result ? format_number(result, column) : '—']
    end
  end

  # Rol «Distribuidor»: su cotización no enseña el costo, la use el formato que la use (Distributors.quote?).
  def hide_cost?
    return @hide_cost if defined?(@hide_cost)

    @hide_cost = Distributors.quote?(@quote)
  end

  # Las variables de Quotes::Formula::VARIABLES para una partida. precio es el capturado (sin IVA); los % como número.
  def formula_values(item, catalog)
    net = item.net_amount
    tax = item.tax_amount
    { 'cantidad' => item.quantity, 'precio' => item.unit_price, 'descuento' => item.discount_percent, 'iva' => item.tax_percent,
      'precio_con_iva' => (item.unit_price.to_d * (1 + (item.tax_percent.to_d / 100))).round(2),
      'importe' => (item.quantity.to_d * item.unit_price.to_d).round(2), 'subtotal' => net, 'monto_iva' => tax,
      'total' => net + tax, 'costo' => catalog&.cost || 0 }
  end

  def format_number(value, column)
    decimals = column['decimals']
    case column['format']
    when 'money' then "#{ActiveSupport::NumberHelper.number_to_currency(value, unit: '$', precision: decimals)} #{@quote.currency}"
    when 'percent' then "#{ActiveSupport::NumberHelper.number_to_rounded(value, precision: decimals)}%"
    else ActiveSupport::NumberHelper.number_to_delimited(ActiveSupport::NumberHelper.number_to_rounded(value, precision: decimals))
    end
  end
end
