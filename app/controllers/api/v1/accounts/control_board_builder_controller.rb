# frozen_string_literal: true

# Dali · Constructor › Tableros (Plan-Informes-BI BI1, solo el Administrador): la plática para armar el tablero de
# control, el indicador en prueba con su vista previa (datos reales), las plantillas (se abren como borrador y se
# guardan con POST /control_boards), los tableros con sus indicadores para editarlos y «Lo que pediste y no hay».
#
#   GET    /control_board_builder           el estado
#   POST   /control_board_builder/messages  { content }  Dali contesta y deja el indicador en prueba (Bi::BuilderChat)
#   PATCH  /control_board_builder/draft     { draft: { title, spec, control } }  cambios a mano en la derecha
#   POST   /control_board_builder/save      { dashboard_id | new_dashboard_name, section }  guarda el indicador en prueba
#                                           (al final de esa sección)
#   POST   /control_board_builder/reset     empieza otra plática
class Api::V1::Accounts::ControlBoardBuilderController < Api::V1::Accounts::BaseController
  include ControlBoardAccess

  MAX_CONTENT = 2000

  before_action :require_board_admin
  before_action :require_control_board

  def show
    render json: state(Bi::BuilderChat.state(Current.account, current_user))
  end

  def messages
    content = params[:content].to_s.strip.first(MAX_CONTENT)
    return render(json: { error: 'Escribe algo.' }, status: :unprocessable_entity) if content.blank?

    render json: state(Bi::BuilderChat.new(bi_ctx).reply(content))
  end

  def draft
    draft = params[:draft].present? ? params.require(:draft).permit!.to_h : nil
    render json: state(Bi::BuilderChat.new(bi_ctx).update_draft(draft))
  end

  def save
    chat = Bi::BuilderChat.new(bi_ctx)
    draft = chat.state['draft'] or return render(json: { error: 'No hay indicador en prueba.' }, status: :unprocessable_entity)

    board = target_board
    board.bi_indicators.create!(indicator_attrs(draft).merge(position: board.bi_indicators.maximum(:position).to_i + 1,
                                                             section: params[:section].presence))
    render json: state(chat.update_draft(nil)).merge(saved_to: Bi::Board::Json.board(board))
  rescue ActiveRecord::RecordInvalid => e
    bi_error(e)
  end

  def reset
    Bi::BuilderChat.reset(Current.account, current_user)
    render json: state(Bi::BuilderChat.state(Current.account, current_user))
  end

  private

  def indicator_attrs(draft)
    { title: draft['title'].presence || Bi::Catalog.find(draft.dig('spec', 'metric'))&.name, spec: draft['spec'],
      control: draft['control'], companion_spec: draft['companion_spec'].presence }
  end

  def target_board
    return Current.account.bi_dashboards.find(params[:dashboard_id]) if params[:dashboard_id].present?

    Current.account.bi_dashboards.create!(name: params[:new_dashboard_name].presence || 'Mi tablero', user: current_user,
                                          filters: { 'tz' => params[:tz] }.compact)
  end

  def state(chat_state)
    draft = chat_state['draft']
    { messages: chat_state['messages'], draft: draft, preview: draft && preview(draft),
      boards: boards_with_indicators,
      templates: Bi::Templates.for(bi_ctx), requests: Current.account.bi_requests.open_requests.order(created_at: :desc).limit(30)
                                                             .map { |r| r.slice(:id, :question, :case_kind, :missing, :created_at) },
      metrics: Bi::Catalog.available(bi_ctx).map(&:to_h), periods: Bi::Period::NAMES,
      assistant_name: Assistant::Settings.name_for(Current.account), available: Bi::BuilderChat.new(bi_ctx).available? }
  end

  # Para editar cada tablero en el Constructor: sus indicadores con el nombre de la métrica.
  def boards_with_indicators
    Current.account.bi_dashboards.includes(:bi_indicators, :user).order(:position, :id).map do |board|
      Bi::Board::Json.board(board).merge(indicators: board.bi_indicators.map { |i| Bi::Board::Json.indicator(i) })
    end
  end

  def preview(draft)
    Bi::Board::Detail.new(bi_ctx, draft['spec'].to_h.merge('control' => draft['control'])).call
  rescue Bi::Query::Denied, Bi::Query::Unknown => e
    { error: e.message }
  end
end
