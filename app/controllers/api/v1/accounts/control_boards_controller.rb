# frozen_string_literal: true

# Informes › Tableros de control (Plan-Informes-BI BI1). Los tableros que el usuario puede abrir y el dashboard
# GENERADO de cada uno, con sus números (Bi::Board::Layout). Armarlos, cambiarlos y borrarlos es del Administrador
# (desde el Constructor › Tableros).
#
#   GET    /control_boards                 tableros visibles y propuestas por aprobar
#   GET    /control_boards/:id             el dashboard generado ({ period, seller_id, tz })
#   GET    /control_boards/:id/export      el tablero en Excel (.xlsx)
#   POST   /control_boards                 { name, template_key?, area?, indicators: [{ title, spec, control, … }] }
#                                          (el borrador del Constructor) o solo { template_key }   (Administrador)
#   PATCH  /control_boards/:id             { name, shared, access_role_ids, position }   (Administrador)
#   PATCH  /control_boards/:id/layout      { sections: [{ key, name }], items: [{ id, section, pinned, size }] } el
#                                          acomodo del Constructor (en ese orden)   (Administrador)
#   DELETE /control_boards/:id             (Administrador)
class Api::V1::Accounts::ControlBoardsController < Api::V1::Accounts::BaseController
  include ControlBoardAccess

  before_action :require_control_board
  before_action :require_board_admin, only: %i[create update destroy layout]

  def index
    boards = BiDashboard.visible_for(Current.account_user)
    admin = Current.account_user&.administrator? || false
    render json: { boards: boards.map { |b| board_row(b) }, proposals: proposals_for(boards), admin: admin,
                   periods: Bi::Period::NAMES }
  end

  def show
    board = visible_board!(params[:id])
    board.count_open! if params[:refresh].blank?
    remember_zone(board)
    render json: Bi::Board::Layout.new(board, bi_ctx, period: params[:period], seller_id: params[:seller_id],
                                                      fresh: params[:refresh].present?).call
  end

  def export
    board = visible_board!(params[:id])
    data = Bi::Board::Export.new(board, bi_ctx, period: params[:period], seller_id: params[:seller_id]).xlsx
    send_data data, filename: "#{board.name.parameterize.presence || 'tablero'}-#{Date.current.iso8601}.xlsx",
                    type: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'
  end

  def create
    render json: Bi::Board::Json.board(new_board)
  rescue ActiveRecord::RecordInvalid, ArgumentError => e
    bi_error(e)
  end

  def update
    board = Current.account.bi_dashboards.find(params[:id])
    board.update!(board_params)
    render json: Bi::Board::Json.board(board)
  rescue ActiveRecord::RecordInvalid => e
    bi_error(e)
  end

  # El acomodo: las secciones y, de cada indicador, su sección, si va en «Lo principal», su tamaño y su orden.
  def layout
    board = Current.account.bi_dashboards.find(params[:id])
    BiDashboard.transaction do
      board.update!(sections: section_params)
      Array(params[:items]).each_with_index { |item, index| place(board, item, index) }
    end
    render json: Bi::Board::Json.board(board.reload)
  rescue ActiveRecord::RecordInvalid => e
    bi_error(e)
  end

  def destroy
    Current.account.bi_dashboards.find(params[:id]).destroy!
    head :ok
  end

  private

  # El borrador del Constructor (con sus indicadores), una plantilla tal cual o un tablero vacío.
  def new_board
    attrs = { name: params[:name], area: params[:area], template_key: params[:template_key], time_zone: params[:tz],
              sections: section_params }
    return Bi::Templates.create!(bi_ctx, attrs, indicator_items) if params.key?(:indicators)
    return Bi::Templates.apply!(bi_ctx, attrs[:template_key], name: attrs[:name], time_zone: attrs[:time_zone]) if attrs[:template_key].present?

    Bi::Templates.create!(bi_ctx, attrs, [])
  end

  def indicator_items
    Array(params[:indicators]).map do |item|
      item.permit!.to_h.slice('title', 'spec', 'control', 'companion_spec', 'pinned', 'section', 'size')
    end
  end

  def section_params = Array(params[:sections]).map { |s| s.permit(:key, :name).to_h }

  def place(board, item, position)
    attrs = { position: position, section: item[:section].presence, pinned: ActiveModel::Type::Boolean.new.cast(item[:pinned]) || false }
    attrs[:size] = item[:size] if BiIndicator::SIZES.include?(item[:size])
    board.bi_indicators.find(item[:id]).update!(attrs)
  end

  def board_params
    params.permit(:name, :area, :shared, :position, access_role_ids: [])
  end

  # El tablero con el peor color de la última revisión de sus indicadores.
  def board_row(board)
    worst = board.bi_indicators.filter_map(&:last_color).max_by { |color| Bi::Board::Layout::COLOR_RANK.fetch(color, 0) }
    Bi::Board::Json.board(board).merge(color: worst)
  end

  def proposals_for(boards)
    ids = boards.map(&:id)
    scope = Current.account.bi_interventions.proposed.joins(:bi_indicator).where(bi_indicators: { bi_dashboard_id: ids })
    scope.includes(:decided_by, bi_indicator: :bi_dashboard).order(created_at: :desc).limit(20).map { |i| Bi::Interventions.as_json(i) }
  end

  # La vigilancia corre en la zona de quien usa el tablero (la del navegador).
  def remember_zone(board)
    tz = params[:tz].to_s
    return if tz.blank? || ActiveSupport::TimeZone[tz].nil? || board.filters['tz'] == tz

    board.update_columns(filters: board.filters.merge('tz' => tz)) # rubocop:disable Rails/SkipsModelValidations
  end
end
