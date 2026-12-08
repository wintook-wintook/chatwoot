module ReportHelper
  private

  def scope
    case params[:type]
    when :account
      account
    when :inbox
      inbox
    when :agent
      user
    when :label
      label
    when :team
      team
    end
  end

  def conversations_count
    (get_grouped_values conversations).count
  end

  def incoming_messages_count
    (get_grouped_values incoming_messages).count
  end

  def outgoing_messages_count
    (get_grouped_values outgoing_messages).count
  end

  def resolutions_count
    (get_grouped_values resolutions).count
  end

  def bot_resolutions_count
    (get_grouped_values bot_resolutions).count
  end

  def bot_handoffs_count
    (get_grouped_values bot_handoffs).count
  end

  # Informes (2026-12-07): sin el chat interno del equipo.
  def conversations
    scope.conversations.where(account_id: account.id, created_at: range).where.not(inbox_id: internal_inbox_ids)
  end

  def incoming_messages
    scope.messages.where(account_id: account.id, created_at: range).where.not(inbox_id: internal_inbox_ids).incoming.unscope(:order)
  end

  def outgoing_messages
    scope.messages.where(account_id: account.id, created_at: range).where.not(inbox_id: internal_inbox_ids).outgoing.unscope(:order)
  end

  def internal_inbox_ids
    @internal_inbox_ids ||= Reports::AttentionRules.internal_inbox_ids(account)
  end

  def resolutions
    scope.reporting_events.joins(:conversation).select(:conversation_id).where(account_id: account.id, name: :conversation_resolved,
                                                                               conversations: { status: :resolved }, created_at: range).distinct
  end

  def bot_resolutions
    scope.reporting_events.joins(:conversation).select(:conversation_id).where(account_id: account.id, name: :conversation_bot_resolved,
                                                                               conversations: { status: :resolved }, created_at: range).distinct
  end

  def bot_handoffs
    scope.reporting_events.joins(:conversation).select(:conversation_id).where(account_id: account.id, name: :conversation_bot_handoff,
                                                                               created_at: range).distinct
  end

  # Informes (2026-12-07): el tiempo típico (Reports::Typical, la mediana) en lugar del promedio.
  def avg_first_response_time
    typical_series('first_response')
  end

  def reply_time
    typical_series('reply_time')
  end

  def avg_resolution_time
    typical_series('conversation_resolved')
  end

  def avg_resolution_time_summary
    typical_summary('conversation_resolved')
  end

  def reply_time_summary
    typical_summary('reply_time')
  end

  def avg_first_response_time_summary
    typical_summary('first_response')
  end

  def typical_series(name)
    events = scope.reporting_events.where(name: name, account_id: account.id)
    get_grouped_values(events)
    Reports::Typical.series(events.where(created_at: range), typical_column, params[:group_by] || 'day',
                            range: range, time_zone: ActiveSupport::TimeZone[(params[:timezone_offset] || 0).to_f]&.name)
  end

  def typical_summary(name)
    Reports::Typical.value(scope.reporting_events.where(name: name, account_id: account.id, created_at: range), typical_column) || 0
  end

  def typical_column
    params[:business_hours].present? ? :value_in_business_hours : :value
  end
end
