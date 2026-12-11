class V2::Reports::BaseSummaryBuilder
  include DateRangeHelper

  private

  def group_by_key
    # Override this method
  end

  # Informes (2026-12-07): el tiempo típico (mediana), no el promedio.
  def get_grouped_average(events)
    Reports::Typical.grouped(events, group_by_key, average_value_key)
  end

  def customer_conversations
    account.conversations.where(created_at: range).where.not(inbox_id: Reports::AttentionRules.internal_inbox_ids(account))
  end

  def average_value_key
    params[:business_hours].present? ? :value_in_business_hours : :value
  end
end
