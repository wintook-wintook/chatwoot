# Plan-Servicio-Taller-Equipos T0/T1 — Catálogos › Tipos de equipo.
#
#   GET    /equipment_types                  los tipos (con cuántos equipos), las plantillas y si el taller ya está activo
#   POST   /equipment_types                  { equipment_type: { name, plural, identifier_label, meter_unit, technician_label,
#                                              fields: [], intake_items: [] } }
#   POST   /equipment_types                  { preset: 'vehicle' } agrega una plantilla (Workshop::Presets) tal cual
#   PATCH  /equipment_types/:id               ·  DELETE /equipment_types/:id (con equipos: se desactiva)
#   POST   /equipment_types/setup            «Activar taller»: el tipo de caso y la mano de obra (Workshop::Setup)
class Api::V1::Accounts::EquipmentTypesController < Api::V1::Accounts::BaseController
  FIELDS = [:name, :plural, :identifier_label, :meter_unit, :technician_label, :active, :position,
            { fields: [:key, :label, :type, :required, { options: [] }] },
            { intake_items: [:key, :label, :kind, :required, { options: [] }] }].freeze

  include RequiresCapability
  # La lista se deja: el formulario de equipos (mantenimientos, ficha del contacto) la usa.
  requires_capability :equipment, except: :index
  before_action :check_read_access
  before_action :check_write_access, except: :index
  before_action :set_type, only: %i[update destroy]

  def index
    types = scope.ordered
    counts = Current.account.customer_assets.where(equipment_type_id: types.select(:id)).group(:equipment_type_id).count
    workshop = Workshop::Setup.case_type_for(Current.account)
    render json: { equipment_types: types.map { |t| type_json(t, counts[t.id].to_i) }, presets: Workshop::Presets.all,
                   workshop: workshop && { case_type_id: workshop.id, name: workshop.name },
                   can_edit: access_grant.catalog_writable? }
  end

  def create
    return create_from_preset if params[:preset].present?

    type = scope.new(type_params.merge(position: scope.maximum(:position).to_i + 1))
    type.save ? render(json: { equipment_type: type_json(type, 0) }, status: :created) : render_errors(type)
  end

  def update
    @type.update(type_params) ? render(json: { equipment_type: type_json(@type, @type.customer_assets.count) }) : render_errors(@type)
  end

  def destroy
    @type.customer_assets.exists? ? @type.update!(active: false) : @type.destroy!
    head :ok
  end

  def setup
    result = Workshop::Setup.new(Current.account, presets: params[:presets]).call
    render json: { case_type_id: result[:case_type].id, case_type: result[:case_type].name,
                   created: result[:created_types].map(&:name), labor_item_id: result[:labor].id }
  end

  private

  def create_from_preset
    preset = Workshop::Presets.find(params[:preset])
    return render(json: { error: 'Plantilla no encontrada' }, status: :not_found) unless preset

    type = scope.find_by(preset: preset['preset']) ||
           scope.create!(preset.merge('position' => scope.maximum(:position).to_i + 1))
    render json: { equipment_type: type_json(type, type.customer_assets.count) }, status: :created
  end

  def scope = EquipmentType.where(account_id: Current.account.id)

  def set_type
    @type = scope.find(params[:id])
  end

  def type_params
    params.require(:equipment_type).permit(*FIELDS)
  end

  def check_read_access
    render_access_denied unless access_grant.catalog_readable? || access_grant.case_area_allowed?
  end

  def check_write_access
    render_access_denied unless access_grant.catalog_writable?
  end

  def render_errors(record)
    render json: { error: record.errors.full_messages.join(', ') }, status: :unprocessable_entity
  end

  def type_json(type, assets_count)
    type.slice(:id, :name, :plural, :identifier_label, :meter_unit, :technician_label, :fields, :intake_items, :preset,
               :position, :active).merge(plural_name: type.plural_name, assets_count: assets_count)
  end
end
