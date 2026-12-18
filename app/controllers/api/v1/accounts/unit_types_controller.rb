# Plan-Venta-Unidades U1 — Catálogos › Tipos de unidad (como Catálogos › Tipos de equipo).
#
#   GET    /unit_types              los tipos (con cuántas unidades), las plantillas y si puede editar
#   POST   /unit_types              { unit_type: { name, plural, identifier_label, visit_label, location_label, aliases: 'carros, coches',
#                                       fields: [{ …, aliases: { 'Pick up' => 'troca, picop' } }] } }
#   POST   /unit_types              { preset: 'car' } agrega una plantilla (UnitSales::Presets) tal cual
#   PATCH  /unit_types/:id          ·  DELETE /unit_types/:id (con unidades: se desactiva)
class Api::V1::Accounts::UnitTypesController < Api::V1::Accounts::BaseController
  FIELDS = [:name, :plural, :identifier_label, :visit_label, :location_label, :active, :position, :aliases,
            { fields: [:key, :label, :type, :required, :title, :prefix, :suffix, { options: [] }, { aliases: {} }] }].freeze

  include RequiresCapability
  requires_capability :unit_inventory
  before_action :check_read_access
  before_action :check_write_access, except: :index
  before_action :set_type, only: %i[update destroy]

  def index
    types = scope.ordered
    units = InventoryUnit.where(account_id: Current.account.id, unit_type_id: types.select(:id)).group(:unit_type_id)
    counts = units.count
    available = units.available.count # lo que ofrece un agente
    rows = types.map { |t| type_json(t, counts[t.id].to_i).merge(available_count: available[t.id].to_i) }
    render json: { unit_types: rows, presets: UnitSales::Presets.all,
                   can_edit: access_grant.catalog_writable? }
  end

  def create
    return create_from_preset if params[:preset].present?

    type = scope.new(type_params.merge(position: scope.maximum(:position).to_i + 1))
    type.save ? render(json: { unit_type: type_json(type, 0) }, status: :created) : render_errors(type)
  end

  def update
    @type.update(type_params) ? render(json: { unit_type: type_json(@type, @type.inventory_units.count) }) : render_errors(@type)
  end

  def destroy
    @type.inventory_units.exists? ? @type.update!(active: false) : @type.destroy!
    head :ok
  end

  private

  def create_from_preset
    preset = UnitSales::Presets.find(params[:preset])
    return render(json: { error: 'Plantilla no encontrada' }, status: :not_found) unless preset

    type = scope.find_by(preset: preset['preset']) ||
           scope.create!(preset.merge('position' => scope.maximum(:position).to_i + 1))
    render json: { unit_type: type_json(type, type.inventory_units.count) }, status: :created
  end

  def scope = UnitType.where(account_id: Current.account.id)

  def set_type
    @type = scope.find(params[:id])
  end

  def type_params
    params.require(:unit_type).permit(*FIELDS)
  end

  # Quien ve Ventas ve el inventario; el distribuidor no (su lista es la de precios).
  def check_read_access
    render_access_denied if access_grant.distributor? || !access_grant.catalog_readable?
  end

  def check_write_access
    render_access_denied unless access_grant.catalog_writable?
  end

  def render_errors(record)
    render json: { error: record.errors.full_messages.join(', ') }, status: :unprocessable_entity
  end

  def type_json(type, units_count)
    type.slice(:id, :name, :plural, :identifier_label, :visit_label, :location_label, :fields, :aliases, :preset, :position, :active)
        .merge(plural_name: type.plural_name, units_count: units_count)
  end
end
