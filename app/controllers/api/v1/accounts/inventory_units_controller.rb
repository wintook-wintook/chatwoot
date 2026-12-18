# Plan-Venta-Unidades U1 — Ventas › Inventario de unidades.
#
#   GET    /inventory_units                    filtros de UnitSales::Search (unit_type_id, status, q, price, fields, sort)
#                                              + page; regresa también cuántas hay por estado
#   GET    /inventory_units/:id · POST · PATCH · DELETE
#   POST   /inventory_units/:id/photos         photos[] (PNG, JPG o WEBP, hasta 10 MB cada una)
#   DELETE /inventory_units/:id/photos/:photo_id  ·  POST /inventory_units/:id/photos/:photo_id/cover (portada)
#   GET    /inventory_units/export?unit_type_id=  CSV del tipo (sin unidades: la plantilla para llenar)
#   POST   /inventory_units/import             file + unit_type_id (UnitSales::Csv)
class Api::V1::Accounts::InventoryUnitsController < Api::V1::Accounts::BaseController
  PER_PAGE = 50
  XLSX = 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'.freeze
  FIELDS = [:unit_type_id, :code, :custom_title, :status, :price, :currency, :description, :location, :map_url,
            :owner_contact_id, :listed_on, { values: {} }].freeze

  include RequiresCapability
  requires_capability :unit_inventory
  before_action :check_read_access
  before_action :check_write_access, except: %i[index show export]
  before_action :set_unit, only: %i[show update destroy photos remove_photo cover_photo]

  def index
    relation = UnitSales::Search.new(Current.account, search_params).relation
    page = [params[:page].to_i, 1].max
    units = relation.includes(:unit_type, :owner_contact, photos_attachments: :blob).offset((page - 1) * PER_PAGE).limit(PER_PAGE)
    render json: { inventory_units: units.map { |unit| unit_json(unit) }, total: relation.count, page: page,
                   per_page: PER_PAGE, counts: status_counts, can_edit: access_grant.catalog_writable? }
  end

  def show
    render json: { inventory_unit: unit_json(@unit) }
  end

  def create
    unit = InventoryUnit.new(unit_params.merge(account_id: Current.account.id, created_by: current_user))
    unit.unit_type = type_scope.find_by(id: unit_params[:unit_type_id])
    unit.save ? render(json: { inventory_unit: unit_json(unit) }, status: :created) : render_errors(unit)
  end

  def update
    attrs = unit_params.except(:unit_type_id)
    @unit.update(attrs) ? render(json: { inventory_unit: unit_json(@unit) }) : render_errors(@unit)
  end

  def destroy
    @unit.photos.purge_later
    @unit.destroy!
    head :ok
  end

  def photos
    files = Array(params[:photos]).compact_blank
    error = photos_error(files)
    return render(json: { error: error }, status: :unprocessable_entity) if error

    @unit.photos.attach(files)
    render json: { inventory_unit: unit_json(@unit.reload) }
  end

  def remove_photo
    photo = @unit.photos.find(params[:photo_id])
    @unit.update!(cover_photo_id: nil) if @unit.cover_photo_id == photo.id
    photo.purge_later
    render json: { inventory_unit: unit_json(@unit.reload) }
  end

  def cover_photo
    @unit.update!(cover_photo_id: @unit.photos.find(params[:photo_id]).id)
    render json: { inventory_unit: unit_json(@unit) }
  end

  # format_type=xlsx: un Excel (el que ofrece la pantalla); si no, CSV.
  def export
    type = type_scope.find(params[:unit_type_id])
    file = UnitSales::Csv.new(Current.account, type)
    name = type.plural_name.parameterize
    return send_data(file.xlsx, filename: "#{name}.xlsx", type: XLSX) if params[:format_type] == 'xlsx'

    send_data "\uFEFF#{file.export}", filename: "#{name}.csv", type: 'text/csv'
  end

  # Excel o CSV (UnitSales::Import). preview=true: qué reconoció y cuántas entrarían, sin guardar. mapping (JSON): lo que el
  # usuario corrigió de cada columna { "0": "code", "4": "" }.
  def import
    type = type_scope.find_by(id: params[:unit_type_id])
    return render(json: { error: 'Elige el tipo de unidad.' }, status: :unprocessable_entity) unless type
    return render(json: { error: 'Falta el archivo.' }, status: :unprocessable_entity) if params[:file].blank?

    import = UnitSales::Import.new(Current.account, type, params[:file].read, user: current_user, mapping: import_mapping)
    render json: params[:preview].to_s == 'true' ? import.preview : import.call
  rescue UnitSales::Import::Invalid, JSON::ParserError => e
    render json: { error: e.message }, status: :unprocessable_entity
  end

  private

  def import_mapping
    data = JSON.parse(params[:mapping]) if params[:mapping].present?
    data if data.is_a?(Hash)
  end

  def type_scope = UnitType.where(account_id: Current.account.id)

  def photos_error(files)
    valid = files.all? { |file| InventoryUnit::PHOTO_TYPES.include?(file.content_type.to_s) && file.size <= InventoryUnit::MAX_PHOTO }
    return 'Las fotos deben ser PNG, JPG o WEBP de hasta 10 MB.' if files.empty? || !valid

    "Máximo #{InventoryUnit::MAX_PHOTOS} fotos por unidad." if @unit.photos.count + files.size > InventoryUnit::MAX_PHOTOS
  end

  def set_unit
    @unit = InventoryUnit.where(account_id: Current.account.id).find(params[:id])
  end

  def unit_params
    params.require(:inventory_unit).permit(*FIELDS)
  end

  # Los filtros de UnitSales::Search. status: «available,reserved» o lista; fields: { year: { min: 2020 } }.
  def search_params
    { unit_type_id: params[:unit_type_id], q: params[:q], sort: params[:sort],
      status: Array(params[:status]).flat_map { |s| s.to_s.split(',') },
      price: nested(:price), fields: nested(:fields) }
  end

  # Los filtros anidados ({ min, max } y los campos del tipo): UnitSales::Search solo usa los campos del tipo.
  def nested(key) = params[key].respond_to?(:permit!) ? params[key].permit!.to_h : {}

  # Por estado, con los mismos filtros salvo el estado (para las pestañas).
  def status_counts
    counts = UnitSales::Search.new(Current.account, search_params.except(:status)).relation.unscope(:order).group(:status).count
    InventoryUnit.statuses.keys.index_with { |status| counts[status].to_i }
  end

  def check_read_access
    render_access_denied if access_grant.distributor? || !access_grant.catalog_readable?
  end

  def check_write_access
    render_access_denied unless access_grant.catalog_writable?
  end

  def render_errors(record)
    render json: { error: record.errors.full_messages.join(', ') }, status: :unprocessable_entity
  end

  def unit_json(unit)
    cover = unit.cover_photo
    unit.slice(:id, :unit_type_id, :code, :title, :custom_title, :status, :currency, :description, :location, :map_url,
               :listed_on, :sold_on, :values)
        .merge(price: unit.price&.to_f, days_listed: unit.days_listed, owner: owner_json(unit.owner_contact),
               cover_url: (url_for(cover) if cover),
               photos: unit.photos.sort_by(&:id).map { |photo| { id: photo.id, url: url_for(photo), cover: photo.id == cover&.id } })
  end

  def owner_json(contact)
    contact && { id: contact.id, name: contact.name, phone_number: contact.phone_number, email: contact.email }
  end
end
