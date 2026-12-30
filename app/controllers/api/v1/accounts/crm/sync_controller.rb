# CrmZeus S1 — sincronización desde el ERP (solo Administrador), como la pantalla syncUM de master2: el navegador pide
# los datos del ERP y luego manda un renglón a la vez, con su bitácora.
#
#   GET  /crm/sync/catalogs             datos del ERP por sección (revisa antes que sea la misma empresa)
#   PUT  /crm/sync/catalogs/:section    { row: {...} } → { ok: true } o { error: "…" } (siempre 200, como master2)
#   GET  /crm/sync/sellers              vendedores del ERP y usuarios de la cuenta con su liga
#   PUT  /crm/sync/sellers              { links: [{ erp_id, user_id }] } → guarda las ligas (todas a la vez)
#   GET  /crm/sync/articles/filters     clasificación para filtrar artículos (nil si el ERP no la tiene)
#   GET  /crm/sync/articles             artículos por sincronizar y por dar de baja: before, limit, code, classification_id
#   PUT  /crm/sync/articles/:section    articles | retired_articles { row: {...} } → { ok: true, notes: [] } o { ok: false, error: "…" }
#   GET  /crm/sync/customers            S3: clientes por sincronizar y por dar de baja: before, limit, code
#   PUT  /crm/sync/customers/:section   customers | retired_customers { row: {...} } → igual que artículos
#   POST /crm/sync/unlink               «Desligar todo»
class Api::V1::Accounts::Crm::SyncController < Api::V1::Accounts::Crm::BaseController
  ROW_FIELDS = %w[erp_id name code symbol amount_in_words iso_code characteristic_erp_id characteristic].freeze

  ARTICLE_FIELDS = [
    'erp_id', 'code', 'name', 'description', 'stockable', 'kit', 'weight', 'sat_code', 'unit', 'unit_sat_code', 'purchase_unit',
    'currency_erp_id', 'currency', 'exempt',
    { prices: %w[erp_id name price currency_erp_id], characteristics: %w[erp_id name], components: %w[erp_id name quantity],
      taxes: [], withholdings: [] }
  ].freeze

  CUSTOMER_FIELDS = [
    'erp_id', 'code', 'name', 'legal_name', 'tax_id', 'seller_erp_id', 'seller', 'currency_erp_id', 'currency', 'credit_days',
    'credit_limit', 'customer_type_erp_id', 'customer_type', 'rating_erp_id', 'rating', 'invoice_email', 'cfdi_use',
    'sat_payment_form',
    { addresses: %w[erp_id primary street exterior_number interior_number neighborhood town city state country postal_code
                    phone phone2 email] }
  ].freeze

  before_action :check_admin_access

  def catalogs
    with_reader { |reader, header| render json: header.merge(sections: reader.catalogs) }
  end

  def write_catalog
    Crm::Sync::CatalogWriter.new(Current.account).write(params[:section], row_params)
    render json: { ok: true }
  rescue Crm::Sync::Error => e
    render json: { ok: false, error: e.message }
  end

  def sellers
    with_reader { |reader, header| render json: header.merge(seller_links(reader).as_json) }
  end

  # Vuelve a leer el ERP: que siga siendo la misma empresa y que los vendedores existan.
  def update_sellers
    with_reader do |reader, header|
      seller_links(reader).save!(links_params)
      render json: header.merge(seller_links(reader).as_json)
    end
  end

  def article_filters
    with_reader { |reader, header| render json: header.merge(classification: reader.article_classification) }
  end

  def articles
    with_reader do |reader, header|
      filters = params.permit(:before, :limit, :code, :classification_id)
      sections = [{ key: 'articles', rows: Crm::Sync::ArticleSelection.new(Current.account, reader, filters).rows }]
      retired = Crm::Sync::ArticleRetirement.new(Current.account).rows(reader, filters)
      sections << { key: 'retired_articles', rows: retired } if retired.any?
      render json: header.merge(sections: sections)
    end
  end

  def write_article
    writer = params[:section] == 'articles' ? Crm::Sync::ArticleWriter : Crm::Sync::ArticleRetirement
    row = params.require(:row).permit(*ARTICLE_FIELDS).to_h
    render json: { ok: true, notes: writer.new(Current.account, Current.user).write(row) }
  rescue Crm::Sync::Error => e
    render json: { ok: false, error: e.message }
  end

  def customers
    with_reader do |reader, header|
      filters = params.permit(:before, :limit, :code)
      sections = [{ key: 'customers', rows: Crm::Sync::CustomerSelection.new(Current.account, reader, filters).rows }]
      retired = Crm::Sync::CustomerRetirement.new(Current.account).rows(reader, filters)
      sections << { key: 'retired_customers', rows: retired } if retired.any?
      render json: header.merge(sections: sections)
    end
  end

  def write_customer
    writer = params[:section] == 'customers' ? Crm::Sync::CustomerWriter : Crm::Sync::CustomerRetirement
    row = params.require(:row).permit(*CUSTOMER_FIELDS).to_h
    render json: { ok: true, notes: writer.new(Current.account, Current.user).write(row) }
  rescue Crm::Sync::Error => e
    render json: { ok: false, error: e.message }
  end

  def unlink
    Crm::Sync::Links.new(Current.account).unlink_all!
    render json: { ok: true, linked_count: 0 }
  end

  private

  # Abre el ERP de Parámetros, revisa que sea la misma empresa y lo cierra al terminar.
  def with_reader
    guard = Crm::Sync::CompanyGuard.new(setting)
    connection = guard.connection
    reader = Crm::Sync::Readers.for(connection)
    begin
      company = reader.company
      guard.check!(company, connection.erp_type)
      Support::ResourceStatus.ok!('crm_erp', Current.account.id) # soporte · I0: el ERP sí contestó
      yield reader, { company: company, erp_type: connection.erp_type }
    ensure
      reader.close
    end
  rescue Crm::Sync::CompanyGuard::Mismatch => e
    render json: { message: e.message, company_mismatch: true }, status: :unprocessable_entity
  rescue Crm::Sync::Error => e
    erp_failed(e, e.message)
  rescue ActionController::ParameterMissing
    raise
  rescue StandardError => e
    erp_failed(e, "No se pudo leer el ERP: #{e.message}")
  end

  # Soporte (docs/dali_terceros_y_correo_plan.md §8 bis, I0): queda anotado para que Dali diga desde cuándo falla.
  def erp_failed(error, message)
    Rails.logger.warn "[CrmZeus sync] #{error.class}: #{error.message}"
    Support::ResourceStatus.error!('crm_erp', Current.account.id, error)
    render json: { message: message }, status: :unprocessable_entity
  end

  def setting
    CrmSetting.for_account(Current.account)
  end

  def seller_links(reader)
    @sellers ||= reader.sellers
    Crm::Sync::SellerLinks.new(Current.account, @sellers)
  end

  # Sin `links` es un error de quien llama, no «quitar todas las ligas».
  def links_params
    raise ActionController::ParameterMissing, :links unless params[:links].is_a?(Array)

    params.permit(links: %i[erp_id user_id])[:links].map(&:to_h)
  end

  def row_params
    params.require(:row).permit(*ROW_FIELDS).to_h
  end
end
