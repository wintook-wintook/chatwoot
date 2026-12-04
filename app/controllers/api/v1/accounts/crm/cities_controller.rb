# CrmZeus — ciudades. Dos usos:
# - Selector del formulario de la organización (O1, como el de CRMZeus): búsqueda por las primeras letras y alta al
#   vuelo (quien tiene Ventas con escritura).
# - ABC en Catálogos → Ubicación → Ciudades (master2 catalogs/cities; solo Administrador): por estado, nombre (50),
#   estado y predeterminada (una por cuenta). No se borra la que usa alguna dirección.
#
#   GET    /crm/cities  ?q= &state_id=            → { cities: [...] } (búsqueda, hasta 30)
#   GET    /crm/cities  ?catalog=true &state_id=  → { items: [...] } (ABC, todas las del estado)
#   POST   /crm/cities  { city: { name, state_id, is_default } }
#   PATCH  /crm/cities/:id · DELETE /crm/cities/:id
class Api::V1::Accounts::Crm::CitiesController < Api::V1::Accounts::Crm::CatalogBaseController
  LIMIT = 30

  # Migración CRM Zeus F3: también desde los domicilios de la organización de Clientes. El ABC (cambio y baja) sigue
  # siendo solo del Administrador; el alta al vuelo del selector, de quien escribe en Ventas o en Clientes.
  skip_before_action :check_sales_access
  skip_before_action :check_admin_access, only: %i[create]
  before_action -> { render_access_denied unless access_grant.allowed?(:sales) || access_grant.allowed?(:clients) }
  before_action -> { render_access_denied unless access_grant.writable?(:sales) || access_grant.writable?(:clients) },
                only: %i[create]

  def index
    if params[:catalog] == 'true'
      # El ABC lista por estado: sin estado (país sin estados) no hay nada que listar.
      return render json: { items: [] } if params[:state_id].blank?

      return super
    end

    scope = relation.order(:name).limit(LIMIT)
    scope = scope.where('crm_cities.name ILIKE ?', "#{CrmCity.sanitize_sql_like(params[:q].to_s.strip)}%") if params[:q].present?
    render json: { cities: scope.map { |city| Crm::CatalogJson.city(city) } }
  end

  # El selector espera `city`; el ABC, `item`. La predeterminada solo la marca el Administrador.
  def create
    state = CrmState.where(account_id: Current.account.id).find(params.require(:city)[:state_id])
    city = state.cities.new(name: params[:city][:name], is_default: access_grant.admin? && params[:city][:is_default] == true)
    return render_errors(city) unless city.save

    json = Crm::CatalogJson.city(city)
    render json: { city: json, item: json }, status: :created
  end

  private

  def relation
    scope = CrmCity.where(account_id: Current.account.id).includes(state: :country)
    params[:state_id].present? ? scope.where(state_id: params[:state_id]) : scope
  end

  def record_params
    params.require(:city).permit(:name, :state_id, :is_default)
  end

  def record_json(record)
    Crm::CatalogJson.city(record)
  end

  def usage_count(record)
    CrmOrganizationAddress.where(account_id: Current.account.id, city_id: record.id).count
  end

  def in_use_message(count)
    "#{used_by(count, 'dirección', 'direcciones')}; no se puede borrar"
  end
end
