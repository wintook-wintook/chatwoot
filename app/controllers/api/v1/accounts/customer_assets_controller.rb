# Plan-Trabajo-Campo R4 — equipos del cliente.
#
#   GET    /customer_assets?contact_id= | ?organization_id=   (los activos; &all=true también los dados de baja)
#   GET    /customer_assets/:id           con su historial de órdenes
#   POST   /customer_assets               PATCH /customer_assets/:id
#          desde la organización sin contact_id: el equipo es de la empresa (2026-12-07); al editar se cambia o quita el
#          contacto, solo por uno de esa organización
#   GET    /customer_assets/lookup?identifier=ABC-123   el equipo con ese identificador (Plan-Servicio-Taller-Equipos T1)
#   GET    /customer_assets/list?q=&equipment_type_id=&page=   Servicio › Equipos: los de todos los clientes, con su dueño,
#                                                          última lectura y la orden abierta
class Api::V1::Accounts::CustomerAssetsController < Api::V1::Accounts::BaseController
  FIELDS = [:contact_id, :organization_id, :name, :brand, :model, :serial, :location, :installed_on, :warranty_until, :notes,
            :active, :equipment_type_id, :identifier, { fields: {} }].freeze

  before_action :check_access
  before_action :check_write, only: %i[create update]
  before_action :set_asset, only: %i[show update]

  LIST_PER_PAGE = 50

  def list
    scope = list_scope
    page = [params[:page].to_i, 1].max
    assets = scope.includes(:contact, :organization,
                            :equipment_type).order(updated_at: :desc).offset((page - 1) * LIST_PER_PAGE).limit(LIST_PER_PAGE).to_a
    open = open_orders(assets.map(&:id))
    @internal_costs = internal_costs(assets)
    render json: { customer_assets: assets.map { |a| list_json(a, open[a.id]) }, total: scope.count, per_page: LIST_PER_PAGE }
  end

  # Con su dueño, para la recepción del taller: «ABC-123» encuentra «abc 123».
  def lookup
    asset = CustomerAsset.find_by_identifier(Current.account, params[:identifier])
    return render(json: { customer_asset: nil }) unless asset

    render json: { customer_asset: asset_json(asset, asset.case_tickets.count).merge(contact_phone: asset.contact&.phone_number) }
  end

  def index
    assets = owner_assets.ordered
    assets = assets.active unless ActiveModel::Type::Boolean.new.cast(params[:all])
    counts = account_case_tickets.where(customer_asset_id: assets.select(:id)).group(:customer_asset_id).count
    render json: { customer_assets: assets.map { |asset| asset_json(asset, counts[asset.id].to_i) } }
  end

  def show
    orders = account_case_tickets.where(customer_asset_id: @asset.id).includes(:assignee, :case_type).order(created_at: :desc)
    render json: { customer_asset: asset_json(@asset, orders.size).merge(history: orders.map { |o| history_json(o) }) }
  end

  def create
    asset = Current.account.customer_assets.new(asset_params)
    asset.save ? render(json: { customer_asset: asset_json(asset, 0) }, status: :created) : render_errors(asset)
  end

  def update
    attrs = asset_params.except(:contact_id, :organization_id)
    return render_errors_text(I18n.t('client_records.errors.contact_not_ours')) unless contact_change(attrs)

    @asset.update(attrs) ? render(json: { customer_asset: asset_json(@asset, 0) }) : render_errors(@asset)
  end

  private

  def check_access
    render_access_denied unless access_grant.allowed?(:clients) || access_grant.case_area_allowed?
  end

  # Dar de alta o cambiar un equipo pide poder escribir (no solo «Ver») en Clientes o en
  # el área de los casos que lo usan.
  def check_write
    render_access_denied unless %i[clients service sales].any? { |area| access_grant.writable?(area) }
  end

  # Buscar por identificador, nombre, marca, modelo, serie o dueño.
  def list_scope
    scope = Current.account.customer_assets.active
    scope = scope.where(equipment_type_id: params[:equipment_type_id]) if params[:equipment_type_id].present?
    scope = owner_filter(scope)
    return scope if params[:q].blank?

    q = "%#{ActiveRecord::Base.sanitize_sql_like(params[:q].to_s.strip)}%"
    key = CustomerAsset.identifier_key(params[:q])
    scope.left_joins(:contact, :organization).where(
      'customer_assets.name ILIKE :q OR customer_assets.brand ILIKE :q OR customer_assets.model ILIKE :q OR ' \
      'customer_assets.serial ILIKE :q OR contacts.name ILIKE :q OR organizations.name ILIKE :q OR customer_assets.identifier_key LIKE :key',
      q: q, key: "%#{key}%"
    )
  end

  def open_orders(ids)
    account_case_tickets.where(customer_asset_id: ids).where.not(status: %w[closed cancelled])
                        .includes(:case_type, :case_type_column).order(:created_at).index_by(&:customer_asset_id)
  end

  def list_json(asset, order)
    asset_json(asset, 0).merge(open_order: order && { id: order.id, folio: order.folio, stage: order.current_stage_column&.label },
                               internal_use: internal_ids.include?(asset.organization_id), internal_cost: @internal_costs&.dig(asset.id))
  end

  # «Taller de uso interno»: ?owner=internal (de tu empresa) | clients (de clientes); sin la capacidad no filtra.
  def owner_filter(scope)
    return scope unless Current.account.capability?(:workshop_internal) && %w[internal clients].include?(params[:owner])

    ids = internal_ids.presence || [0]
    return scope.where(organization_id: ids) if params[:owner] == 'internal'

    scope.where('customer_assets.organization_id IS NULL OR customer_assets.organization_id NOT IN (?)', ids)
  end

  def internal_ids = Current.account.internal_org_ids

  # Lo gastado en los equipos de tu empresa (solo con «Taller de uso interno»).
  def internal_costs(assets)
    own = assets.select { |a| internal_ids.include?(a.organization_id) }.map(&:id)
    return {} unless own.any? && Current.account.capability?(:workshop_internal)

    Workshop::InternalCost.call(Current.account, own)
  end

  def set_asset
    @asset = Current.account.customer_assets.find(params[:id])
  rescue ActiveRecord::RecordNotFound
    render json: { error: I18n.t('maintenance_plans.errors.asset_not_found') }, status: :not_found
  end

  # Cambiar el contacto: a uno de la organización del equipo, o «ninguno» si el equipo es de una organización.
  def contact_change(attrs)
    return true unless params[:customer_asset]&.key?(:contact_id)

    change = ClientRecords::ContactChange.new(@asset, params[:customer_asset][:contact_id]).call
    change && attrs.merge!(change)
  end

  def asset_params
    data = params.require(:customer_asset).permit(*FIELDS)
    if data[:equipment_type_id].present?
      data[:equipment_type_id] = EquipmentType.where(account_id: Current.account.id, id: data[:equipment_type_id]).pick(:id)
    end
    data
  end

  def render_errors_text(text) = render(json: { error: text }, status: :unprocessable_entity)

  def render_errors(record)
    render json: { error: record.errors.full_messages.join(', ') }, status: :unprocessable_entity
  end

  # Del contacto o, con organization_id, de toda la organización (Plan-Organizaciones O2).
  def owner_assets
    assets = Current.account.customer_assets
    return assets.where(organization_id: params[:organization_id]) if params[:organization_id].present?

    params[:contact_id].present? ? assets.where(contact_id: params[:contact_id]) : assets.none
  end

  def asset_json(asset, orders_count)
    asset.slice(:id, :contact_id, :organization_id, :name, :brand, :model, :serial, :location, :installed_on).symbolize_keys.merge(
      warranty_until: asset.warranty_until, under_warranty: asset.under_warranty?, notes: asset.notes,
      active: asset.active, orders_count: orders_count, equipment_type_id: asset.equipment_type_id,
      equipment_type: asset.equipment_type&.name, identifier: asset.identifier, fields: asset.fields,
      meter_value: asset.meter_value&.to_f, meter_unit: asset.equipment_type&.meter_unit, meter_read_at: asset.meter_read_at,
      display_name: asset.display_name
    ).merge(owner_json(asset))
  end

  # De quién es: el contacto y la organización (sin contacto cuando es de la empresa).
  def owner_json(asset) = { contact_name: asset.contact&.name, organization_name: asset.organization&.name }

  def history_json(order)
    { id: order.id, folio: order.folio, title: order.title, status: order.status, created_at: order.created_at,
      resolved_at: order.resolved_at, assignee: order.assignee&.name, report_sent_at: order.report_sent_at }
  end
end
