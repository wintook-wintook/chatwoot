# KANBAN0725-CONTROLLER
class Api::V1::Accounts::Conversations::KanbanController < Api::V1::Accounts::BaseController
  # NO usar before_action :check_authorization por ahora
  # El BaseController ya maneja la autenticación básica

  def filter_by_kanban_type
    conversations = build_conversations_query
    conversations = conversations.where(kanban_type_process_id: params[:kanban_type_process_id]) if params[:kanban_type_process_id].present?
    render_response(conversations)
  end

  def filter_by_kanban_process
    conversations = build_conversations_query
    conversations = conversations.where(kanban_process_id: params[:kanban_process_id]) if params[:kanban_process_id].present?
    render_response(conversations)
  end

  def filter_by_both_kanban
    conversations = build_conversations_query
    conversations = apply_kanban_filters(conversations)
    conversations = recent_in_closed_column(conversations)
    render_response(conversations)
  end

  private

  # Las mismas que ve en Conversaciones (ConversationFinder): solo de sus bandejas, del
  # chat interno solo donde participa y, con «Solo lo suyo», las suyas.
  def build_conversations_query
    scope = Current.account.conversations.where(inbox_id: Current.user.assigned_inboxes.select(:id))
    scope = InternalChannel::Access.scope(scope, Current.user, Current.account)
    access_grant.conversations(scope).includes(:account, :assignee, :contact, :inbox, :kanban_process)
  end

  def apply_kanban_filters(conversations)
    conversations = conversations.where(kanban_type_process_id: params[:kanban_type_process_id]) if params[:kanban_type_process_id].present?
    conversations = conversations.where(kanban_process_id: params[:kanban_process_id]) if params[:kanban_process_id].present?
    conversations = conversations.where(status: params[:status]) if params[:status].present?
    conversations = conversations.where(assignee_id: assignee_param) if params[:assignee_id].present?
    conversations
  end

  # Filtro «Usuario» del embudo (2026-12-10): un usuario o «unassigned» (sin responsable). Dentro de lo que ya puede ver.
  def assignee_param = params[:assignee_id].to_s == 'unassigned' ? nil : params[:assignee_id]

  # Embudo de contactos — para que «Convertido» y «Descartado» no crezcan sin fin, con
  # `closed_days` solo van las tarjetas que llegaron a esa columna en esos días (o, si
  # se movieron antes de que hubiera bitácora, las conversaciones de esos días). Las
  # que quedan fuera solo se cuentan (`older_count`), para el «+ N más antiguas».
  # «Hoy» (2026-12-09): `closed_since` = la medianoche de quien ve el embudo (su hora), en lugar de días.
  def recent_in_closed_column(conversations)
    since = closed_cutoff
    return conversations unless since && params[:kanban_process_id].present?

    column = Current.account.kanban_processes.find_by(id: params[:kanban_process_id])
    return conversations unless column && (column.stage_converted? || column.stage_discarded?)

    arrived = 'COALESCE(conversations.kanban_moved_at, conversations.created_at)'
    @older_count = conversations.where("#{arrived} < ?", since).count
    conversations.where("#{arrived} >= ?", since)
  end

  def closed_cutoff
    if params[:closed_since].present?
      Time.zone.parse(params[:closed_since].to_s)
    elsif params[:closed_days].to_i.positive?
      params[:closed_days].to_i.days.ago
    end
  rescue ArgumentError
    nil
  end

  # Embudo de contactos — la tarjeta muestra quién la movió y por qué, y el último
  # caso que nació de la conversación (el chip «→ F-102»).
  def with_funnel_info(conversations)
    list = conversations.to_a
    cases = cases_by_conversation(list.map(&:id))
    people = User.where(id: list.filter_map(&:kanban_moved_by_id).uniq).pluck(:id, :name).to_h
    cold = cold_ids(list)
    list.map do |conversation|
      conversation.push_event_data.merge(
        kanban_move: kanban_move_json(conversation, people),
        case_ticket: cases[conversation.id],
        kanban_cold: cold.include?(conversation.id)
      )
    end
  end

  # E2 — «Frío»: tarjeta abierta cuyo cliente no escribe en los días del tablero.
  def cold_ids(list) # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    boards = KanbanTypeProcess.where(id: list.map(&:kanban_type_process_id).uniq).where.not(cold_after_days: nil)
                              .index_by(&:id)
    candidates = list.select { |c| boards[c.kanban_type_process_id] && c.kanban_process&.stage_open? }
    return Set.new if candidates.empty?

    last = Message.unscoped.where(conversation_id: candidates.map(&:id), message_type: :incoming)
                  .group(:conversation_id).maximum(:created_at)
    candidates.select do |c|
      (last[c.id] || c.created_at) < boards[c.kanban_type_process_id].cold_after_days.days.ago
    end.to_set(&:id)
  end

  def kanban_move_json(conversation, people)
    return nil if conversation.kanban_moved_at.nil?

    { source: conversation.kanban_move_source, reason: conversation.kanban_move_reason,
      at: conversation.kanban_moved_at.to_i, by: people[conversation.kanban_moved_by_id] }
  end

  def cases_by_conversation(ids)
    return {} if ids.empty?

    CaseTicket.where(account_id: Current.account.id, conversation_id: ids)
              .order(created_at: :desc).pluck(:conversation_id, :id, :folio)
              .each_with_object({}) { |(conversation_id, id, folio), map| map[conversation_id] ||= { id: id, folio: folio } }
  end

  def render_response(conversations)
    render json: {
      data: with_funnel_info(conversations),
      meta: {
        count: conversations.count,
        older_count: @older_count.to_i,
        current_page: 1,
        filters_applied: {
          kanban_type_process_id: params[:kanban_type_process_id],
          kanban_process_id: params[:kanban_process_id],
          status: params[:status],
          assignee_id: params[:assignee_id]
        }
      }
    }
  rescue StandardError => e
    render json: { error: e.message }, status: :unprocessable_entity
  end
end
