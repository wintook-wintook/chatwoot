# Dali D5a — tratos para actuar (listas, estancadas, los que cubren la meta), para
# Sales::Insights. Usa sus permisos (open_opportunities, user_ids) y su `today`.
module Sales::InsightsDeals
  private

  def stale_block(ids)
    stale = V2::Reports::Cases::PipelineStaleBuilder.new(account: @account, params: pipeline_params(ids)).build
    { threshold_days: stale[:threshold_days], count: stale[:items].size,
      items: stale[:items].first(self.class::LIMIT).map { |i| i.slice(:folio, :title, :assignee_name, :stage, :days, :amount, :currency) } }
  end

  def gap_deals(range, ids, currency)
    rest = [Time.current, range.begin].max.to_date..range.end.to_date
    deal_rows(open_opportunities(ids).where(currency: currency, expected_close_at: rest)
      .order(Arel.sql('amount * COALESCE(probability, 50) DESC NULLS LAST')))
  end

  def deal_filter(scope, filter, ids)
    return committed_deals(scope, filter) if filter.start_with?('committed')

    case filter
    when 'closing_this_week' then scope.where(expected_close_at: today.all_week).order(:expected_close_at)
    when 'overdue' then scope.where(expected_close_at: ...today).order(:expected_close_at)
    when 'stale' then scope.where(id: stale_ids(ids))
    when 'top_open' then scope.order(Arel.sql('amount DESC NULLS LAST'))
    when 'won_recent' then scope.order(outcome_at: :desc)
    else scope.where(expected_close_at: today.all_month).order(Arel.sql('amount DESC NULLS LAST'))
    end
  end

  # Como la pestaña «Comprometidas» del Dashboard: por la fecha que prometió el cliente.
  def committed_deals(scope, filter)
    scope = scope.committed_open.without_internal_use(@account).order(:expected_close_at)
    dates = { 'committed_this_week' => today..today.end_of_week, 'committed_overdue' => ...today }[filter]
    dates ? scope.where(expected_close_at: dates) : scope
  end

  def stale_ids(ids)
    items = V2::Reports::Cases::PipelineStaleBuilder.new(account: @account, params: pipeline_params(ids)).build[:items]
    items.pluck(:id)
  end

  def pipeline_params(ids)
    ActionController::Parameters.new(ids ? { assignee_id: ids.first } : {}).permit!
  end

  def deal_rows(scope)
    scope.includes(:assignee, :contact, :organization, :case_type_column).limit(self.class::LIMIT).map { |t| deal_row(t) }
  end

  def deal_row(ticket)
    { id: ticket.id, folio: ticket.folio, title: ticket.title, client: (ticket.organization || ticket.contact)&.name,
      seller: ticket.assignee&.name, stage: ticket.case_type_column&.label, amount: ticket.amount&.to_f,
      currency: ticket.currency, probability: ticket.probability, expected_close_at: ticket.expected_close_at&.iso8601,
      committed: ticket.committed_at.present? }
  end

  # Lo comprometido por el cliente, por tipo de oportunidad (como «Dinero en juego» › Comprometido por tipo, 2026-12-04):
  # sin lo de Uso interno, por moneda; overdue = lo de fecha prometida ya pasada.
  def committed_by_type(open)
    open = open.without_internal_use(@account)
    names = @account.case_types.pluck(:id, :name).to_h
    keys = %i[open_count open_amount committed_count committed_amount committed_overdue]
    open.group(:case_type_id, :currency).pluck(:case_type_id, :currency, *committed_sums).map do |row|
      { type: names[row[0]], currency: row[1] }.merge(keys.zip(row.drop(2).map { |v| v.is_a?(Integer) ? v : v.to_f }).to_h)
    end
  end

  def committed_sums
    committed = 'committed_at IS NOT NULL'
    [Arel.sql('COUNT(*)'), Arel.sql('COALESCE(SUM(amount), 0)'), Arel.sql("COUNT(*) FILTER (WHERE #{committed})"),
     Arel.sql("COALESCE(SUM(amount) FILTER (WHERE #{committed}), 0)"),
     Arel.sql("COALESCE(SUM(amount) FILTER (WHERE #{committed} AND expected_close_at < CURRENT_DATE), 0)")]
  end
end
