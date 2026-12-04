# Cotizaciones › Formatos — arma lo que se ve en el documento de una cotización con su formato. Lo usan la liga
# del cliente (public/quotes/show), la vista previa del diseñador y el PDF (Quotes::Pdf), con la misma vista
# quotes/_document (solo tablas y CSS sencillo: así sale igual en el navegador y en wkhtmltopdf).
#
#   doc = Quotes::Document.new(quote, format: nil, inline_images: false)
#   doc.blocks → %w[header client items …] (los prendidos, en orden) · doc.rows · doc.totals · doc.company …
# El logo va por alto (chico/mediano/grande) o por ancho de la hoja (un tercio, mitad, dos tercios, banda): crece
# en proporción, sin deformarse, y sin pasar de un tope de alto (un logo cuadrado no llena todo el ancho).
# inline_images: el logo y las fotos van dentro del HTML (data:) para el PDF; si no, con su URL.
class Quotes::Document
  include Quotes::DocumentColumns
  include Quotes::DocumentPages
  include Quotes::DocumentSignatures
  include Quotes::DocumentVariables

  # Las que se pueden escribir en los textos ({{total_letra}}…): Quotes::DocumentVariables.
  VARIABLES = %w[cliente empresa_cliente folio vendedor vendedor_telefono vendedor_correo vigencia condicion_pago empresa
                 total total_letra moneda moneda_nombre].freeze
  LOGO_SIZES = { 'small' => 40, 'medium' => 64, 'large' => 96 }.freeze
  LOGO_WIDTHS = { 'third' => 33, 'half' => 50, 'two_thirds' => 67, 'full' => 100 }.freeze # % de la hoja
  LOGO_MAX_HEIGHT = { 'full' => 220 }.tap { |h| h.default = 180 }.freeze
  PAGE_WIDTH = 720 # px de lo que cabe en una hoja carta con sus márgenes (para el tope de alto)

  attr_reader :quote, :format

  # paged: el PDF por hojas (Quotes::Pdf con wkhtmltopdf parchado): el encabezado y el pie pueden salir en cada hoja.
  def initialize(quote, format: nil, inline_images: false, paged: false)
    @quote = quote
    @format = format || QuoteFormat.for(quote)
    @inline = inline_images
    @paged = paged
  end

  def config = @format.config
  def brand = config['brand']
  # Los bloques prendidos, en orden; en el PDF por hojas, sin los que van arriba o abajo de cada hoja.
  def blocks = config['blocks'].select { |b| b['on'] }.pluck('key') - in_page_regions
  def logo_height = LOGO_SIZES.fetch(brand['logo_size'], 64)
  def company = @company ||= Quotes::Company.for(@quote.account, @format)
  def company_fields = config.dig('header', 'fields').select { |key| company[key].present? }
  def columns = config.dig('items', 'columns')
  def column?(key) = columns.include?(key)
  def prices_with_tax? = config.dig('items', 'prices_with_tax')
  def option?(block, key) = config.dig(block, key) ? true : false
  def align(block) = @format.block_align(block)

  def logo_src
    return @logo_src if defined?(@logo_src)

    @logo_src = image_src(logo_attachment)
  end

  # :height (chico/mediano/grande, como siempre) · :third · :wide (mitad, dos tercios) · :banner (todo el ancho)
  def logo_mode
    case brand['logo_size']
    when 'full' then :banner
    when 'half', 'two_thirds' then :wide
    when 'third' then :third
    else :height
    end
  end

  # La banda y el logo al centro van en su propio renglón, arriba del encabezado.
  def logo_above? = logo_mode == :banner || brand['logo_position'] == 'center'

  # El ancho de la celda del logo cuando va a un lado.
  def logo_cell_width = logo_mode == :height ? '1%' : "#{LOGO_WIDTHS.fetch(brand['logo_size'])}%"

  # cell: la imagen dentro de su celda (el % es de la celda); si no, en su renglón (el % es de la hoja).
  def logo_style(cell: false)
    return "height: #{logo_height}px;" if logo_mode == :height

    width = logo_page_width
    width = width * 100 / LOGO_WIDTHS.fetch(brand['logo_size']) if cell
    "width: #{width.round(1)}%; height: auto;"
  end

  # Lo que pide el formato o menos si la imagen, con su proporción, pasaría del tope de alto.
  def logo_page_width
    target = LOGO_WIDTHS.fetch(brand['logo_size'])
    ratio = logo_ratio
    return target.to_f unless ratio

    [target.to_f, LOGO_MAX_HEIGHT[brand['logo_size']] * ratio * 100 / PAGE_WIDTH].min
  end

  def date = (@quote.created_at || Time.current).to_date
  def folio = @quote.number ? @quote.folio : 'COT-0000'

  # Los datos del cliente que pide el formato y que tiene.
  def client_rows
    contact = @quote.contact
    organization = @quote.organization || contact&.organization
    values = { 'name' => contact&.name, 'organization' => organization&.name, 'tax_id' => organization&.tax_id,
               'email' => contact&.email, 'phone' => contact&.phone_number }
    config.dig('client', 'fields').filter_map { |key| [key, values[key]] if values[key].present? }
  end

  # Los datos del vendedor que pide el formato y que tiene (el teléfono es el de la cuenta: Ajustes › Agentes).
  def seller_rows
    values = seller
    config.dig('header', 'seller_fields').filter_map { |key| [key, values[key]] if values[key].present? }
  end

  # Los datos de la cotización que pide el formato bajo el folio y la fecha, y que tiene: [[llave, texto]].
  def quote_rows
    values = { 'valid_until' => @quote.valid_until&.strftime('%d/%m/%Y'), 'payment_term' => @quote.payment_term_name }
    config.dig('header', 'quote_fields').filter_map { |key| [key, values[key]] if values[key].present? }
  end

  def rows
    @rows ||= @quote.items.map { |item| row(item) }
  end

  def totals
    @totals ||= begin
      items = @quote.items.to_a
      gross = items.sum { |i| i.quantity.to_d * i.unit_price.to_d }
      net = items.sum(&:net_amount)
      tax = items.sum(&:tax_amount)
      withheld = @quote.apply_withholdings? ? items.sum(&:withholding_amount) : 0
      { subtotal: gross.round(2), discount: (gross - net).round(2), tax: tax.round(2), withheld: withheld.round(2),
        total: (net + tax - withheld).round(2), taxes: tax_lines(items), withholdings: withholding_lines(items) }
    end
  end

  # El total con letra (renglón de Totales y {{total_letra}}); las monedas que no conoce, con el texto del catálogo.
  def amount_in_words = Quotes::AmountInWords.call(totals[:total], @quote.currency, words: currency_record&.amount_in_words)

  # Condiciones. Si el formato trae las suyas, mandan esas (en la cotización se bloquean);
  # si no, la condición general elegida (Catálogos › Condiciones generales) y después el texto libre de la cotización,
  # con sus variables llenas. Las enviadas o cerradas antes de esto (terms_legacy): las suyas o, si no, las del formato.
  def terms
    return @quote.terms.presence || format_terms if @quote.terms_legacy? # como antes

    format_terms.presence || [@quote.general_condition_text, @quote.terms].compact_blank.map { |text| fill(text) }.join("\n\n")
  end

  def format_terms = fill(config.dig('terms', 'text'))
  def text(block) = fill(config.dig(block, 'text'))

  def money(value) = "#{ActiveSupport::NumberHelper.number_to_currency(value, unit: '$', precision: 2)} #{@quote.currency}"

  private

  # «IVA 16 %» => 160.00 (agrupado por porcentaje) y cada impuesto adicional por su nombre («IEPS 8 %» => 80.00).
  def tax_lines(items)
    sums = Hash.new(0)
    items.each do |item|
      extras = extra_tax_amounts(item)
      sums["IVA #{item.tax_percent.to_d.to_s('F').delete_suffix('.0')} %"] += item.tax_amount - extras.sum(&:last)
      extras.each { |name, amount| sums[name] += amount }
    end
    sums.filter_map { |name, amount| [name, amount.round(2)] if amount.positive? }
  end

  # [[«IEPS 8 %», 80.0]] — los impuestos adicionales de la partida (Migración CRM Zeus).
  def extra_tax_amounts(item)
    Array(item.extra_taxes).map { |tax| [tax['name'], (item.net_amount * tax['percent'].to_d / 100).round(2)] }
  end

  def withholding_lines(items)
    return [] unless @quote.apply_withholdings?

    items.each_with_object(Hash.new(0)) do |item, sums|
      Array(item.withholdings).each { |row| sums[row['name']] += (item.net_amount * row['percent'].to_d / 100).round(2) }
    end.to_a
  end

  def row(item)
    with_tax = prices_with_tax?
    factor = with_tax ? 1 + (item.all_tax_percent / 100) : 1
    catalog = item.catalog_item
    unit_price = (item.unit_price.to_d * factor).round(2)
    { item: item, sku: catalog&.sku, category: catalog&.category, image: (image_src(catalog&.image, thumb: true) if column?('image')),
      unit_price: unit_price, gross: (item.quantity.to_d * unit_price).round(2),
      amount: with_tax ? item.net_amount + item.tax_amount : item.net_amount, custom: custom_values(item, catalog) }
  end

  def fill(text)
    return '' if text.blank?

    values = variables
    text.gsub(/\{\{\s*(\w+)\s*\}\}/) { values.fetch(Regexp.last_match(1), '').to_s }
  end

  def seller
    @seller ||= begin
      user = @quote.assignee
      phone = user && @quote.account.account_users.find_by(user_id: user.id)&.phone
      { 'name' => user&.name, 'phone' => phone, 'email' => user&.email }
    end
  end

  def logo_attachment
    return @logo_attachment if defined?(@logo_attachment)

    @logo_attachment = Quotes::Company.logo(@quote.account, @format)
  end

  # Ancho / alto de la imagen (de lo que ActiveStorage midió al subirla; si no la ha medido, se mide aquí).
  def logo_ratio
    blob = logo_attachment&.blob
    return unless blob

    blob.analyze unless blob.analyzed?
    width, height = blob.metadata.values_at('width', 'height')
    width.to_f / height if width.to_i.positive? && height.to_i.positive?
  rescue StandardError => e
    Rails.logger.warn("[Quotes::Document] logo: #{e.class}: #{e.message}")
    nil
  end

  def image_src(attachment, thumb: false)
    return unless attachment&.attached?

    @inline ? inline(attachment, thumb) : url(attachment)
  rescue StandardError => e
    Rails.logger.warn("[Quotes::Document] imagen: #{e.class}: #{e.message}")
    nil
  end

  def url(attachment)
    host = ENV.fetch('FRONTEND_URL', '')
    "#{host}#{Rails.application.routes.url_helpers.rails_blob_path(attachment, only_path: true)}"
  end

  # Para el PDF: la imagen dentro del HTML (las fotos de producto, reducidas).
  def inline(attachment, thumb)
    blob = attachment.blob
    data = thumb && blob.variable? ? attachment.variant(resize_to_limit: [160, 160]).processed.download : blob.download
    "data:#{blob.content_type};base64,#{Base64.strict_encode64(data)}"
  end
end
