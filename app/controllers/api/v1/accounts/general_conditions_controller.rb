# Catálogos › Condiciones generales: bloques de texto de condiciones (con variables) que se eligen en la cotización.
#
#   GET    /general_conditions        todas, con cuántas cotizaciones usan cada una, y las variables que se pueden usar
#   POST   /general_conditions        PATCH /general_conditions/:id
#   DELETE /general_conditions/:id    solo si ninguna cotización la usa (si no: desactivarla)
#
# La consulta quien ve cotizaciones; la cambia quien edita el catálogo (Ventas en «Todo»).
class Api::V1::Accounts::GeneralConditionsController < Api::V1::Accounts::BaseController
  before_action :check_read_access, only: :index
  before_action :check_write_access, except: :index
  before_action :set_condition, only: %i[update destroy]

  def index
    render json: payload
  end

  def create
    condition = Current.account.general_conditions.new(condition_params)
    condition.save ? render(json: payload, status: :created) : render_errors(condition)
  end

  def update
    @condition.update(condition_params) ? render(json: payload) : render_errors(@condition)
  end

  def destroy
    return render_error(I18n.t('general_conditions.in_use')) if @condition.in_use?

    @condition.destroy!
    render json: payload
  end

  private

  def check_read_access
    render_access_denied unless access_grant.case_area_allowed?
  end

  def check_write_access
    render_access_denied unless access_grant.catalog_writable?
  end

  def set_condition
    @condition = Current.account.general_conditions.find(params[:id])
  rescue ActiveRecord::RecordNotFound
    render json: { error: I18n.t('general_conditions.not_found') }, status: :not_found
  end

  def condition_params
    params.require(:general_condition).permit(:title, :body, :active)
  end

  def payload
    uses = Current.account.quotes.where.not(general_condition_id: nil).group(:general_condition_id).count
    { general_conditions: Current.account.general_conditions.ordered.map do |condition|
      condition.slice(:id, :title, :body, :active).merge(quotes: uses[condition.id].to_i)
    end, variables: Quotes::Document::VARIABLES, can_edit: access_grant.catalog_writable? }
  end

  def render_error(message)
    render json: { error: message }, status: :unprocessable_entity
  end

  def render_errors(record)
    render json: { error: record.errors.full_messages.join(', ') }, status: :unprocessable_entity
  end
end
