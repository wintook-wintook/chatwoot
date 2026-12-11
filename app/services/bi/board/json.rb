# frozen_string_literal: true

# Tablero de control — cómo se manda un tablero y un indicador a la pantalla (sin números: esos los genera Layout).
module Bi::Board::Json
  module_function

  def board(board)
    { id: board.id, name: board.name, area: board.area, shared: board.shared, access_role_ids: board.access_role_ids,
      owner: board.user&.name, user_id: board.user_id, template_key: board.template_key, position: board.position, sections: board.sections,
      indicators_count: board.bi_indicators.size, filters: board.filters.except('tz'), updated_at: board.updated_at }
  end

  def indicator(indicator)
    { id: indicator.id, dashboard_id: indicator.bi_dashboard_id, title: indicator.title, kind: indicator.kind, spec: indicator.spec,
      companion_spec: indicator.companion_spec, control: indicator.control, state: indicator.state, pinned: indicator.pinned,
      section: indicator.section, size: indicator.size,
      position: indicator.position, learning_until: indicator.learning_until, last_color: indicator.last_color,
      last_checked_at: indicator.last_checked_at, metric: indicator.metric&.to_h }
  end
end
