# frozen_string_literal: true

# Tablero de control — los indicadores: el detalle de uno (cualquiera que vea su tablero), la vista previa de un
# pedido suelto (Constructor y «¿cómo se calculó?»), el catálogo de métricas de este usuario y, solo el Administrador,
# agregar, cambiar, ordenar y quitar.
#
#   GET    /control_board_indicators/metrics        el catálogo que este usuario puede usar
#   POST   /control_board_indicators/preview        { spec, control }  el detalle y el color, sin guardar
#   POST   /control_board_indicators/suggest_goal   { spec }  la meta sugerida con la historia
#   GET    /control_board_indicators/:id            el detalle (tendencia, comparativos, desgloses, quién, bitácora)
#   POST   /control_board_indicators                { dashboard_id, title, spec, control, companion_spec, pinned }
#   PATCH  /control_board_indicators/:id            lo mismo
#   POST   /control_board_indicators/reorder        { ids: [] }
#   DELETE /control_board_indicators/:id
class Api::V1::Accounts::ControlBoardIndicatorsController < Api::V1::Accounts::BaseController
  include ControlBoardAccess

  before_action :require_control_board, except: %i[metrics preview]
  before_action :require_board_admin, only: %i[create update destroy reorder]

  def metrics
    render json: { metrics: Bi::Catalog.available(bi_ctx).map(&:to_h), periods: Bi::Period::NAMES }
  end

  def preview
    spec = params.require(:spec).permit!.to_h
    detail = Bi::Board::Detail.new(bi_ctx, spec.merge('control' => params[:control]&.permit!&.to_h)).call
    render json: detail
  rescue Bi::Query::Denied, Bi::Query::Unknown, ArgumentError => e
    bi_error(e)
  end

  def suggest_goal
    render json: Bi::Controls::SuggestedGoal.for(bi_ctx, params.require(:spec).permit!.to_h)
  rescue Bi::Query::Denied, Bi::Query::Unknown => e
    bi_error(e)
  end

  def show
    indicator = Current.account.bi_indicators.find(params[:id])
    visible_board!(indicator.bi_dashboard_id)
    spec = Bi::Board::Layout.new(indicator.bi_dashboard, bi_ctx, period: params[:period], seller_id: params[:seller_id]).spec_for(indicator.spec)
    render json: Bi::Board::Detail.new(bi_ctx, spec, indicator: indicator).call.merge(indicator: Bi::Board::Json.indicator(indicator))
  rescue Bi::Query::Denied, Bi::Query::Unknown => e
    bi_error(e)
  end

  def create
    board = Current.account.bi_dashboards.find(params[:dashboard_id])
    indicator = board.bi_indicators.create!(indicator_params.merge(position: board.bi_indicators.maximum(:position).to_i + 1))
    render json: Bi::Board::Json.indicator(indicator)
  rescue ActiveRecord::RecordInvalid => e
    bi_error(e)
  end

  def update
    indicator = Current.account.bi_indicators.find(params[:id])
    indicator.assign_attributes(indicator_params)
    indicator.learning_until = nil if indicator.will_save_change_to_control? && indicator.state == 'informative'
    indicator.save!
    render json: Bi::Board::Json.indicator(indicator)
  rescue ActiveRecord::RecordInvalid => e
    bi_error(e)
  end

  def reorder
    Array(params[:ids]).each_with_index do |id, i|
      Current.account.bi_indicators.where(id: id).update_all(position: i) # rubocop:disable Rails/SkipsModelValidations
    end
    head :ok
  end

  def destroy
    Current.account.bi_indicators.find(params[:id]).destroy!
    head :ok
  end

  private

  def indicator_params
    attrs = params.permit(:title, :pinned, :position, :section, :size).to_h
    attrs[:spec] = params[:spec].permit!.to_h if params[:spec]
    %i[control companion_spec].each { |key| attrs[key] = json_param(key) if params.key?(key) }
    attrs
  end

  # Un objeto libre (control o pedido en pareja); vacío = quitarlo.
  def json_param(key) = params[key].present? ? params[key].permit!.to_h : nil
end
