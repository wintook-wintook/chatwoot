# Cotizaciones › Formatos — los formatos de la empresa y sus datos (encabezado).
#
#   GET    /quote_formats                     formatos, datos de la empresa, si hay PDF y si puede editar
#   POST   /quote_formats                     (quote_format: name, is_default, settings)
#   PATCH  /quote_formats/:id                 DELETE /quote_formats/:id (sus cotizaciones usan el de por omisión)
#   POST   /quote_formats/:id/duplicate       (name?, settings?) copia con su logo; sin nombre, «… (copia)»
#   POST   /quote_formats/:id/export          (settings?, name?, logo, company) → el .json para llevarlo a otra cuenta
#   POST   /quote_formats/import              (file) crea un formato nuevo con ese .json (Quotes::FormatTransfer)
#   POST   /quote_formats/:id/logo            (logo) · DELETE /quote_formats/:id/logo   el logo propio del formato
#   PATCH  /quote_formats/company             (company: legal_name, tax_id, address, phone, email, website)
#   POST   /quote_formats/company_logo        (logo) · DELETE /quote_formats/company_logo
#   POST   /quote_formats/pdf_preview         (settings, id?, quote_id?) → el PDF por hojas de lo que está en pantalla
#   POST   /quote_formats/preview             (settings, id?, quote_id?) → { html, formula_errors } con una cotización real
#                                             o de ejemplo; formula_errors: el error de cada columna calculada (nil = bien)
#
# Los usa quien ve cotizaciones (para escoger el formato); los cambia quien edita el catálogo (Ventas en «Todo»).
class Api::V1::Accounts::QuoteFormatsController < Api::V1::Accounts::BaseController
  before_action :check_read_access
  before_action :check_write_access, except: %i[index preview pdf_preview]
  before_action :set_format, only: %i[update destroy duplicate export logo remove_logo]

  def index
    QuoteFormat.ensure_for!(Current.account)
    render json: payload
  end

  def create
    format = Current.account.quote_formats.new(format_params)
    format.save ? render(json: payload, status: :created) : render_errors(format)
  end

  def update
    @format.update(format_params) ? render(json: payload) : render_errors(@format)
  end

  def destroy
    return render_error(I18n.t('quote_formats.errors.last')) if Current.account.quote_formats.count == 1

    was_default = @format.is_default?
    @format.destroy!
    Current.account.quote_formats.order(:id).first&.update!(is_default: true) if was_default
    render json: payload
  end

  # name: el de la copia (si no, «… (copia)») · settings: lo que está en pantalla, aunque no se haya guardado.
  def duplicate
    settings = params[:settings].present? ? params[:settings].to_unsafe_h : @format.settings
    copy = Current.account.quote_formats.new(name: copy_name, settings: settings)
    return render_errors(copy) unless copy.save

    copy.logo.attach(@format.logo.blob) if @format.logo.attached?
    render json: payload, status: :created
  end

  # Lo que está en pantalla (aunque no se haya guardado), con su logo guardado si se pide.
  def export
    data = Quotes::FormatTransfer.export(@format, settings: params[:settings].presence&.to_unsafe_h, name: params[:name],
                                                  logo: flag(:logo, true), company: flag(:company, false))
    send_data JSON.pretty_generate(data), filename: Quotes::FormatTransfer.filename(data), type: 'application/json'
  end

  def import
    file = params[:file]
    return render_error(I18n.t('quote_formats.import.invalid')) unless file.respond_to?(:read)

    format = Quotes::FormatTransfer.import!(Current.account, file.read(Quotes::FormatTransfer::FILE_MAX + 1))
    render json: payload.merge(imported_id: format.id), status: :created
  rescue Quotes::FormatTransfer::Error => e
    render_error(e.message)
  end

  def logo
    return render_error(I18n.t('quote_formats.errors.logo')) unless image?(params[:logo])

    @format.logo.attach(params[:logo])
    measure(@format.logo)
    render json: payload
  end

  def remove_logo
    @format.logo.purge if @format.logo.attached?
    render json: payload
  end

  def company
    setting = CaseSetting.for_account(Current.account)
    setting.update!(company_profile: Quotes::Company.clean(params.require(:company).permit(*QuoteFormat::COMPANY_FIELDS).to_h))
    render json: payload
  end

  def company_logo
    return render_error(I18n.t('quote_formats.errors.logo')) unless image?(params[:logo])

    logo = CaseSetting.for_account(Current.account).company_logo
    logo.attach(params[:logo])
    measure(logo)
    render json: payload
  end

  def remove_company_logo
    setting = CaseSetting.for_account(Current.account)
    setting.company_logo.purge if setting.company_logo.attached?
    render json: payload
  end

  # La vista previa con lo que está en pantalla (sin guardar).
  def preview
    doc = Quotes::Document.new(sample_quote, format: preview_format)
    render json: { html: preview_html(doc), formula_errors: doc.custom_columns.pluck('error') }
  end

  # El PDF de lo que está en pantalla, por hojas (el diseñador lo abre en otra pestaña con «Ver PDF»).
  def pdf_preview
    return render_error(I18n.t('quote_formats.pdf_unavailable')) unless Quotes::Pdf.available?

    pdf = Quotes::Pdf.new(sample_quote, format: preview_format)
    send_data pdf.render, filename: pdf.filename, type: 'application/pdf', disposition: 'inline'
  rescue Quotes::Pdf::Error => e
    render_error(e.message)
  end

  private

  def preview_format
    format = Current.account.quote_formats.find_by(id: params[:id]) || Current.account.quote_formats.new(name: 'preview')
    format.settings = Quotes::FormatSettings.clean(params.fetch(:settings, {}).to_unsafe_h) if params.key?(:settings)
    format
  end

  def flag(key, default) = params.key?(key) ? ActiveModel::Type::Boolean.new.cast(params[key]) : default

  def copy_name = (params[:name].to_s.squish.presence || "#{@format.name} (#{I18n.t('quote_formats.copy')})").first(80)

  def sample_quote = Quotes::SampleQuote.for(Current.account, current_user, access_grant, params[:quote_id])

  def preview_html(doc)
    render_to_string(template: 'quotes/standalone', layout: false, locals: { doc: doc, pdf: false }, formats: [:html])
  end

  def set_format
    @format = Current.account.quote_formats.find(params[:id])
  rescue ActiveRecord::RecordNotFound
    render json: { error: I18n.t('quote_formats.errors.not_found') }, status: :not_found
  end

  def format_params
    permitted = params.require(:quote_format).permit(:name, :is_default)
    permitted[:settings] = params[:quote_format][:settings].to_unsafe_h if params[:quote_format][:settings].present?
    permitted
  end

  def payload
    setting = CaseSetting.for_account(Current.account)
    { formats: Current.account.quote_formats.ordered.map { |f| format_json(f) },
      company: Quotes::Company.clean(setting.company_profile.to_h)
                              .merge('logo_url' => logo_url(setting.company_logo), 'logo_px' => logo_px(setting.company_logo)),
      account_name: Current.account.name, can_edit: writable?, pdf: Quotes::Pdf.available?, pdf_paged: Quotes::Pdf.paged?,
      variables: Quotes::Document::VARIABLES, fonts: QuoteFormat::FONTS, blocks: QuoteFormat::BLOCKS,
      aligns: QuoteFormat::ALIGNS, alignable: QuoteFormat::ALIGNABLE, signature_aligns: QuoteFormat::SIGNATURE_ALIGNS,
      formula: { variables: Quotes::Formula::VARIABLES, functions: Quotes::Formula::FUNCTIONS.keys,
                 formats: QuoteFormat::CUSTOM_FORMATS, max: QuoteFormat::CUSTOM_COLUMNS_MAX },
      pages: { headers: QuoteFormat::PAGE_HEADERS, footers: QuoteFormat::PAGE_FOOTERS, signatures: QuoteFormat::PAGE_SIGNATURES,
               reduced_fields: QuoteFormat::REDUCED_FIELDS,
               page_footer_fields: QuoteFormat::PAGE_FOOTER_FIELDS, header_heights: QuoteFormat::HEADER_HEIGHTS },
      defaults: QuoteFormat::DEFAULTS, default_labels: default_labels }
  end

  # Los nombres de siempre (en el idioma de quien ve), para mostrarlos en gris en los campos de nombre propio.
  def default_labels
    doc = Quotes::Document.new(Current.account.quotes.new, format: QuoteFormat.new(settings: {}))
    { columns: QuoteFormat::ITEM_COLUMNS.index_with { |key| doc.default_column_label(key, with_tax: false) },
      price_with_tax: doc.default_column_label('price', with_tax: true),
      totals: QuoteFormat::TOTAL_LABELS.transform_values { |key| I18n.t(key) } }
  end

  def format_json(format)
    { id: format.id, name: format.name, is_default: format.is_default, settings: format.config,
      logo_url: logo_url(format.logo), logo_px: logo_px(format.logo), quotes: format.quotes.count }
  end

  def logo_url(attachment)
    url_for(attachment) if attachment.attached?
  end

  # [ancho, alto] para que el diseñador avise si la imagen es chica para el tamaño escogido.
  def logo_px(attachment)
    return unless attachment.attached?

    attachment.blob.metadata.values_at('width', 'height') if attachment.blob.metadata['width']
  end

  # Las medidas al momento (si no, las toma un job después y el aviso del diseñador no sale a la primera).
  def measure(attachment)
    attachment.blob.analyze unless attachment.blob.analyzed?
  rescue StandardError => e
    Rails.logger.warn("[QuoteFormats] medir logo: #{e.class}: #{e.message}")
  end

  def image?(file)
    file.respond_to?(:content_type) && CatalogItem::IMAGE_TYPES.include?(file.content_type.to_s) && file.size <= 2.megabytes
  end

  def writable? = access_grant.catalog_writable?

  def check_read_access
    render_access_denied unless access_grant.case_area_allowed?
  end

  def check_write_access
    render_access_denied unless writable?
  end

  def render_error(message)
    render json: { error: [message] }, status: :unprocessable_entity
  end

  def render_errors(record)
    render json: { error: record.errors.full_messages }, status: :unprocessable_entity
  end
end
