# == Schema Information
#
# Table name: quote_formats
#
#  id         :bigint           not null, primary key
#  is_default :boolean          default(FALSE), not null
#  name       :string           not null
#  settings   :jsonb            not null
#  created_at :datetime         not null
#  updated_at :datetime         not null
#  account_id :bigint           not null
#
# Indexes
#
#  index_quote_formats_on_account_id  (account_id)
#
# Foreign Keys
#
#  fk_rails_...  (account_id => accounts.id)
#

# Cotizaciones › Formatos — cómo se ve la cotización (la liga del cliente, su impresión y el PDF). La empresa
# diseña varios con bloques y escoge uno por cotización; uno es el de por omisión (Dali y los agentes lo usan).
#
#   brand    color, tipografía, hoja (carta/A4), logo (posición y tamaño: por alto o por ancho, hasta una banda)
#   blocks   [{ key, on, align? }] en orden: header, client, intro, items, totals, terms, bank, signatures, footer
#   header   qué datos de la empresa se ven (show_name: la razón social); company: los que cambian en este formato;
#            seller_fields: qué datos del vendedor salen junto al folio (nombre, teléfono, correo);
#            quote_fields: los de la cotización bajo el folio y la fecha (vigencia, condición de pago)
#   client   qué datos del cliente · intro/terms/bank/footer: textos (intro con variables {{cliente}}…)
#   items    order: todas las columnas en orden (ITEM_COLUMNS y las calculadas custom_N) · columns: las que se ven ·
#            precios con IVA · custom_columns: columnas calculadas [{ key, label, formula, format, decimals }] ·
#            labels: { columna => nombre propio } (vacío = el de siempre)
#   totals   IVA desglosado, retenciones una por una, total con letra · labels: { renglón => nombre propio }
#   signatures  firma del vendedor y del cliente (seller/client) y qué dice cada una bajo la línea: seller_fields
#            (nombre, celular, correo, empresa), client_name (Firma de aceptación, contacto, empresa del cliente o
#            ambos), client_fields (RFC, teléfono, correo) y seller_text/client_text (hasta 3 renglones, con variables);
#            space: el espacio para firmar arriba de las líneas (SIGNATURE_SPACES)
#   pages    hojas del PDF: header/footer/signatures (PAGE_HEADERS/PAGE_FOOTERS/PAGE_SIGNATURES), page_numbers, repeat_table_header,
#            header_height, reduced_fields, page_footer_fields y page_footer_text (con variables)
# Los datos de la empresa salen de case_settings.company_profile (Quotes::Company). Lo que no esté en settings
# toma el valor de DEFAULTS (config).
class QuoteFormat < ApplicationRecord
  BLOCKS = %w[header client intro items totals terms bank signatures footer].freeze
  FONTS = %w[Inter Roboto Lato Montserrat Merriweather].freeze
  COMPANY_FIELDS = %w[legal_name tax_id address phone email website].freeze
  CLIENT_FIELDS = %w[name organization tax_id email phone].freeze
  SELLER_FIELDS = %w[name phone email].freeze # el teléfono: account_users.phone (Ajustes › Agentes)
  # Los datos de la cotización bajo el folio y la fecha (payment_term: Catálogos › Condiciones de pago).
  QUOTE_FIELDS = %w[valid_until payment_term].freeze
  # Las columnas de las partidas en su orden de fábrica; todas se pueden mover y ocultar (items.order / items.columns).
  ITEM_COLUMNS = %w[image sku description category quantity unit price amount discount tax total].freeze
  # Las que antes siempre salían: un formato sin items.order (de antes de poder ordenar) las muestra.
  ALWAYS_SHOWN_BEFORE = %w[description quantity price total].freeze
  # Los renglones del recuadro de totales que se pueden renombrar (totals.labels) y de dónde sale su nombre de fábrica.
  TOTAL_LABELS = { 'subtotal' => 'public_quotes.subtotal', 'discount' => 'public_quotes.discount', 'tax' => 'public_quotes.tax',
                   'withholdings' => 'quote_formats.withholdings', 'total' => 'public_quotes.total',
                   'amount_in_words' => 'quote_formats.amount_in_words' }.freeze
  LABEL_MAX = 40
  # Hojas del PDF (pages): encabezado y pie por hoja, como en un reporteador (Quotes::Pdf con wkhtmltopdf parchado).
  #   header: first (solo en la 1ª, como siempre) · all (el mismo en todas) · reduced (completo en la 1ª y uno reducido después)
  #   footer: end (al final del documento) · last (al pie de la última hoja) · all (en todas) · page_and_end (pie de
  #           página en todas y el pie del documento al final)
  PAGE_HEADERS = %w[first all reduced].freeze
  PAGE_FOOTERS = %w[end last all page_and_end].freeze
  REDUCED_FIELDS = %w[logo company folio client date payment_term].freeze
  PAGE_FOOTER_FIELDS = %w[contact folio].freeze
  HEADER_HEIGHTS = %w[auto 25 40 60 80].freeze # mm; auto = calculado con el logo y las líneas
  # signatures: in_place (donde esté el bloque Firmas) · last (al pie de la última hoja) · all (al pie de cada hoja)
  PAGE_SIGNATURES = %w[in_place last all].freeze
  # Columnas calculadas de las partidas (Quotes::Formula): cuántas y cómo se muestra el resultado.
  CUSTOM_COLUMNS_MAX = 5
  CUSTOM_FORMATS = %w[money number percent].freeze
  # Tamaño del logo: chico/mediano/grande por alto (40/64/96 px); los demás por ancho de la hoja (Quotes::Document).
  LOGO_SIZES = %w[small medium large third half two_thirds full].freeze
  ALIGNS = %w[left center right justify].freeze
  # Los bloques de texto que se pueden alinear, con su alineación de fábrica (en blocks: { key, on, align }).
  ALIGNABLE = { 'client' => 'left', 'intro' => 'left', 'terms' => 'left', 'bank' => 'left', 'footer' => 'center',
                'signatures' => 'spread' }.freeze
  # Firmas: spread = separadas a los lados (vendedor a la izquierda, cliente a la derecha, como siempre); left/center/
  # right = juntas, una al lado de la otra, en ese lado.
  SIGNATURE_ALIGNS = %w[spread left center right].freeze
  def self.aligns_for(key) = key == 'signatures' ? SIGNATURE_ALIGNS : ALIGNS
  # Lo que dice cada firma bajo la línea (Quotes::DocumentSignatures). Por omisión, como siempre.
  SELLER_SIGNATURE_FIELDS = %w[name phone email company].freeze
  CLIENT_SIGNATURE_NAMES = %w[acceptance contact organization both].freeze
  CLIENT_SIGNATURE_FIELDS = %w[tax_id phone email].freeze
  SIGNATURE_TEXT_LINES = 3
  SIGNATURE_LINE_MAX = 120
  # Espacio para firmar arriba de las dos líneas (el mismo para ambas): normal = como siempre; los demás, en mm.
  SIGNATURE_SPACES = %w[normal small medium large xlarge].freeze
  SIGNATURE_SPACE_MM = { 'small' => 15, 'medium' => 25, 'large' => 35, 'xlarge' => 50 }.freeze

  DEFAULTS = {
    'brand' => { 'color' => '#4f46e5', 'font' => 'Inter', 'paper' => 'letter', 'logo_position' => 'left', 'logo_size' => 'medium' },
    'blocks' => BLOCKS.map { |key| { 'key' => key, 'on' => %w[intro bank].exclude?(key) } },
    'header' => { 'fields' => %w[legal_name tax_id address phone email], 'show_name' => true, 'company' => {},
                  'seller_fields' => %w[name], 'quote_fields' => %w[valid_until] },
    'client' => { 'fields' => %w[name organization email phone] },
    'intro' => { 'text' => '' },
    'items' => { 'columns' => %w[unit discount tax], 'prices_with_tax' => false },
    'totals' => { 'tax_breakdown' => true, 'withholdings' => true, 'amount_in_words' => false },
    'terms' => { 'text' => '' },
    'bank' => { 'text' => '' },
    'signatures' => { 'seller' => false, 'client' => true, 'seller_fields' => %w[name company], 'seller_text' => '',
                      'client_name' => 'acceptance', 'client_fields' => [], 'client_text' => '', 'space' => 'normal' },
    'footer' => { 'text' => '' },
    'pages' => { 'header' => 'first', 'footer' => 'end', 'signatures' => 'in_place', 'page_numbers' => true,
                 'repeat_table_header' => true,
                 'header_height' => 'auto', 'reduced_fields' => %w[logo company folio], 'page_footer_fields' => %w[contact],
                 'page_footer_text' => '' }
  }.freeze

  belongs_to :account
  has_many :quotes, dependent: :nullify
  has_one_attached :logo

  before_validation :clean_settings
  validates :name, presence: true, length: { maximum: 80 }
  validate :logo_ok, if: -> { logo.attached? }
  validate :formulas_ok
  after_save :single_default, if: :is_default?

  scope :ordered, -> { order(is_default: :desc, name: :asc) }

  # El de la cotización, el de por omisión o, si la cuenta no tiene, uno de fábrica sin guardar.
  def self.for(quote)
    quote.quote_format || default_for(quote.account)
  end

  def self.default_for(account)
    account.quote_formats.find_by(is_default: true) || account.quote_formats.order(:id).first ||
      account.quote_formats.new(name: I18n.t('quote_formats.default_name'), settings: {})
  end

  # La primera vez: uno «Formato principal» por omisión.
  def self.ensure_for!(account)
    return if account.quote_formats.exists?

    account.quote_formats.create!(name: I18n.t('quote_formats.default_name'), is_default: true, settings: {})
  end

  # Lo guardado encima de DEFAULTS (los bloques nuevos que no estén se agregan al final, apagados).
  def config
    @config = nil if settings_changed?
    @config ||= begin
      merged = DEFAULTS.deep_merge(settings.to_h.except('blocks'))
      merged['blocks'] = ordered_blocks
      merged['items'] = ordered_items(merged['items'])
      merged
    end
  end

  def block_on?(key) = config['blocks'].any? { |b| b['key'] == key && b['on'] }

  # Las columnas calculadas, con el error de su fórmula si está mal escrita (nil si está bien).
  def custom_columns
    Array(config.dig('items', 'custom_columns')).map { |column| column.merge('error' => Quotes::Formula.error(column['formula'])) }
  end

  # left · center · right · justify (la guardada o la de fábrica del bloque).
  def block_align(key) = config['blocks'].find { |b| b['key'] == key }&.dig('align') || ALIGNABLE.fetch(key, 'left')

  private

  # El orden con todas las columnas (las que falten, al final) y las visibles en ese orden. Sin orden guardado (los
  # formatos de antes): el de fábrica, con las calculadas antes del Total y Concepto/Cantidad/Precio/Total a la vista.
  def ordered_items(items)
    items = items.merge('custom_columns' => Quotes::FormatSettings.with_keys(Array(items['custom_columns'])))
    customs = items['custom_columns'].pluck('key')
    keys = ITEM_COLUMNS + customs
    saved = items['order']
    order = saved ? (saved & keys) | keys : (ITEM_COLUMNS - ['total']) + customs + ['total']
    visible = saved ? Array(items['columns']) : Array(items['columns']) + ALWAYS_SHOWN_BEFORE + customs
    items.merge('order' => order, 'columns' => order & visible)
  end

  def ordered_blocks
    return DEFAULTS['blocks'].map(&:dup) if settings.to_h['blocks'].blank?

    saved = Quotes::FormatSettings.blocks(settings.to_h['blocks'])
    saved + (BLOCKS - saved.pluck('key')).map { |key| { 'key' => key, 'on' => false } }
  end

  # Solo lo que se conoce, con sus topes.
  def clean_settings
    self.name = name.to_s.squish
    self.settings = Quotes::FormatSettings.clean(settings.to_h)
  end

  def single_default
    account.quote_formats.where.not(id: id).where(is_default: true).update_all(is_default: false) # rubocop:disable Rails/SkipsModelValidations
  end

  def formulas_ok
    custom_columns.each do |column|
      errors.add(:base, I18n.t('quote_formats.errors.formula', label: column['label'], error: column['error'])) if column['error']
    end
  end

  def logo_ok
    errors.add(:logo, 'debe ser PNG, JPG o WEBP') unless CatalogItem::IMAGE_TYPES.include?(logo.blob.content_type)
    errors.add(:logo, 'debe pesar menos de 2 MB') if logo.blob.byte_size > 2.megabytes
  end
end
