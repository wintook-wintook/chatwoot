# Plan-Catalogo-Cotizaciones C1 — Ventas › Catálogo.
#
#   GET   /catalog_items            ?q= &kind= &category_id= (con sus subcategorías) &active=true|false|all &page=
#   GET   /catalog_items/categories las categorías activas (texto completo, para sugerir)
#   GET   /catalog_items/export     CSV
#   POST  /catalog_items/import     CSV (file): actualiza por clave, si no, por nombre
#   POST  /catalog_items            PATCH /catalog_items/:id
#   POST  /catalog_items/:id/image  (image) · DELETE /catalog_items/:id/image   la foto del producto
#   POST  /catalog_items/:id/catalog  el que estaba «por catalogar» queda catalogado
#
# Migración CRM Zeus: ?catalog_status=uncatalogued (por catalogar) · ?sellable=true (lo que se cotiza: activo y sin
# ventas suspendidas). Al guardar llegan también `components` (si es kit) y `prices` (por lista): reemplazan los que hay.
#
# Lo consulta quien tiene Ventas o Servicio; lo edita Ventas con «Todo» (o el
# Administrador). El costo solo viaja con «Ver montos». No se borra: se desactiva.
class Api::V1::Accounts::CatalogItemsController < Api::V1::Accounts::BaseController
  require 'csv'

  PER_PAGE = 50
  ZEUS_FIELDS = CatalogItems::ZeusParts::FIELDS # Migración CRM Zeus: estatus, kit, compra y peso, notas

  before_action :check_read_access
  before_action :check_write_access, only: %i[create update import image remove_image mark_catalogued]
  before_action :set_item, only: %i[update image remove_image mark_catalogued]

  def index
    CatalogParameters.ensure!(Current.account)
    items = filtered.ordered
    page = [params[:page].to_i, 1].max
    count = items.count
    render json: {
      catalog_items: items.offset((page - 1) * PER_PAGE).limit(PER_PAGE).map { |item| item_json(item) },
      meta: { count: count, page: page, per_page: PER_PAGE, can_edit: access_grant.catalog_writable?,
              uncatalogued: catalog.uncatalogued.count, distributor_note: (distributor_note if count.zero?) }.compact
    }
  end

  def categories
    categories = Current.account.catalog_categories.where(active: true).includes(:parent).map(&:path).sort_by(&:downcase)
    render json: { categories: categories }
  end

  def create
    item = catalog.new(item_params.merge(created_by: current_user, updated_by: current_user))
    return render_errors(item) unless CatalogItems::ZeusParts.save(item, params[:catalog_item])

    render json: { catalog_item: item_json(item) }, status: :created
  end

  def update
    @item.assign_attributes(item_params.merge(updated_by: current_user))
    CatalogItems::ZeusParts.save(@item, params[:catalog_item]) ? render(json: { catalog_item: item_json(@item) }) : render_errors(@item)
  end

  def mark_catalogued
    render json: { catalog_item: item_json(@item.tap { |item| item.catalog!(current_user) }) }
  end

  def image
    return render json: { error: [I18n.t('catalog_items.image.invalid')] }, status: :unprocessable_entity if params[:image].blank?

    file = params[:image]
    ok_type = CatalogItem::IMAGE_TYPES.include?(file.content_type.to_s) && file.size <= CatalogItem::MAX_IMAGE
    return render json: { error: [I18n.t('catalog_items.image.invalid')] }, status: :unprocessable_entity unless ok_type

    @item.image.attach(file)
    render json: { catalog_item: item_json(@item) }
  end

  def remove_image
    @item.image.purge if @item.image.attached?
    render json: { catalog_item: item_json(@item) }
  end

  # Las columnas de CatalogItems::CsvFields (las mismas que acepta «Importar»).
  def export
    csv = CatalogItems::CsvExport.new(Current.account, show_cost: access_grant.can?(:see_amounts)).call
    send_data "\uFEFF#{csv}", filename: 'catalogo.csv', type: 'text/csv'
  end

  def import
    return render json: { error: I18n.t('catalog_items.import.no_file') }, status: :unprocessable_entity if params[:file].blank?

    CatalogParameters.ensure!(Current.account)
    table = CSV.parse(params[:file].read.force_encoding('UTF-8').delete_prefix("\uFEFF"), headers: true)
    result = CatalogItems::CsvImport.new(Current.account, show_cost: access_grant.can?(:see_amounts)).call(table)
    render json: result
  rescue CSV::MalformedCSVError => e
    render json: { error: e.message }, status: :unprocessable_entity
  end

  private

  def catalog
    Current.account.catalog_items
  end

  def filtered
    items = unlisted
    items = items.where(id: CatalogItemPrice.where(price_list_id: distributor_list_id).select(:catalog_item_id)) if distributor?
    items
  end

  def unlisted
    items = catalog.search(params[:q]).of_kind(params[:kind])
    items = by_ids(by_category(items)).zeus_filtered(params[:catalog_status], params[:sellable])
    case params[:active].to_s
    when 'all' then items
    when 'false' then items.where(active: false)
    else items.active
    end
  end

  # Distribuidor (2026-12-03): solo los productos de su lista, con su precio, sin costo ni las otras listas.
  def distributor? = access_grant.distributor?

  # Si el distribuidor no encuentra nada, el porqué: no tiene lista de precios, o lo que busca no tiene precio en ella.
  def distributor_note
    return unless distributor?
    return 'no_list' unless distributor_list_id

    'not_in_list' if params[:q].present? && unlisted.exists?
  end

  def distributor_list_id = (@distributor_list_id ||= Distributors.price_list_id(Current.account_user))

  def for_distributor(json, item)
    row = item.list_prices.find_by(price_list_id: distributor_list_id)
    price = row ? item.quote_unit_price(row.price).to_f : 0
    mine = json['prices'].to_a.select { |p| p[:price_list_id] == distributor_list_id }
    json.merge(price: row&.price.to_f, cost: nil, quote_price: price).merge('prices' => mine)
  end

  def set_item
    @item = catalog.find(params[:id])
  rescue ActiveRecord::RecordNotFound
    render json: { error: I18n.t('catalog_items.not_found') }, status: :not_found
  end

  def item_params
    permitted = params.require(:catalog_item).permit(:name, :sku, :kind, :category, :unit, :price, :currency, :description, :active,
                                                     :catalog_category_id, :catalog_unit_id, :tax_rate_id, :price_includes_tax, :sat_code,
                                                     :duration_minutes, :variable_price, *ZEUS_FIELDS,
                                                     withholding_rate_ids: [], extra_tax_rate_ids: [])
    permitted[:cost] = params[:catalog_item][:cost] if access_grant.can?(:see_amounts) && params[:catalog_item].key?(:cost)
    permitted
  end

  def check_read_access
    render_access_denied unless access_grant.catalog_readable?
  end

  def check_write_access
    render_access_denied unless access_grant.catalog_writable?
  end

  def render_errors(item)
    render json: { error: item.errors.full_messages }, status: :unprocessable_entity
  end

  def item_json(item) = distributor? ? for_distributor(base_item_json(item), item) : base_item_json(item)

  def base_item_json(item)
    {
      id: item.id, name: item.name, sku: item.sku, kind: item.kind, category: item.category, unit: item.unit,
      price: item.price.to_f, currency: item.currency, description: item.description, active: item.active,
      duration_minutes: item.duration_minutes,
      cost: (item.cost&.to_f if access_grant.can?(:see_amounts)),
      image_url: (url_for(item.image) if item.image.attached?)
    }.merge(parameters_json(item)).merge(CatalogItems::ZeusParts.json(item))
  end

  # Productos y servicios › Parámetros: sus listas, y el impuesto y precio con que entra a una partida.
  def parameters_json(item)
    { catalog_category_id: item.catalog_category_id, catalog_unit_id: item.catalog_unit_id, tax_rate_id: item.tax_rate_id,
      price_includes_tax: item.price_includes_tax, sat_code: item.sat_code, tax_name: item.effective_tax_rate&.name,
      variable_price: item.variable_price,
      tax_percent: item.quote_tax_percent.to_f, quote_price: item.quote_unit_price.to_f,
      withholding_rate_ids: item.withholding_rate_ids, withholdings: item.quote_withholdings }
  end

  # Los de una campaña (Ofrecer: ?ids=1,2).
  def by_ids(items)
    params[:ids].present? ? items.where(id: params[:ids].to_s.split(',').map(&:to_i)) : items
  end

  # Por categoría: la del texto (como antes) o la de la lista con sus subcategorías.
  def by_category(items)
    items = items.where(category: params[:category]) if params[:category].present?
    return items if params[:category_id].blank?

    category = Current.account.catalog_categories.find_by(id: params[:category_id])
    items.where(catalog_category_id: category ? category.self_and_child_ids : [])
  end
end
