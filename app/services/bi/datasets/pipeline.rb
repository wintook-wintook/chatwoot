# frozen_string_literal: true

# Tablero de control — el embudo de ahora (fotos): abierto, ponderado, compromisos vencidos y estancadas. Mismas
# reglas que el Dashboard de ventas y Sales::Insights (las oportunidades que el usuario puede ver).
class Bi::Datasets::Pipeline < Bi::Datasets::Base
  def measure(metric, _range, filters)
    open = open_scope(filters)
    case metric.key
    when 'pipeline.open_amount' then money(open.where.not(currency: nil).group(:currency).sum(:amount))
    when 'pipeline.weighted_amount' then money(open.where.not(currency: nil).group(:currency).sum(weighted_sql))
    when 'pipeline.committed_overdue' then number(committed_overdue(open).count)
    when 'pipeline.stale_deals' then number(stale(filters).size)
    end
  end

  def breakdown(metric, dim, _range, filters)
    case metric.key
    when 'pipeline.stale_deals' then number_rows(stale(filters).group_by { |r| r[:assignee_name] }.transform_values(&:size))
    when 'pipeline.committed_overdue' then by_user(committed_overdue(open_scope(filters)).group(:assignee_id).count)
    else amount_rows(metric, dim, filters)
    end
  end

  def rows(metric, filters)
    list = metric.key == 'pipeline.stale_deals' ? stale(filters) : committed_overdue(open_scope(filters)).map { |t| deal(t) }
    list.first(LIST_LIMIT).map { |r| deal_row(r) }
  end

  private

  def amount_rows(metric, dim, filters)
    sum = metric.key == 'pipeline.weighted_amount' ? weighted_sql : :amount
    main = open_scope(filters).where(currency: ctx.main_currency)
    return by_user(main.group(:assignee_id).sum(sum), currency: ctx.main_currency) unless dim == 'stage'

    number_rows(main.left_joins(:case_type_column).group('case_type_columns.label').sum(sum), currency: ctx.main_currency)
  end

  def deal_row(deal)
    days = deal[:days_in_stage] && I18n.t('bi.days', n: deal[:days_in_stage])
    { label: "#{deal[:folio]} · #{deal[:title]}", detail: [deal[:assignee_name], deal[:stage], days].compact.join(' · '),
      value: deal[:amount], currency: deal[:currency], path: "#{base_path}/tickets/#{deal[:id]}", assignee_id: deal[:assignee_id] }
  end

  def open_scope(filters)
    scope = ctx.grant.case_tickets(@account.case_tickets.commercial).where(status: CaseTicket::PENDING_STATUSES)
    ids = seller_ids(filters)
    ids ? scope.where(assignee_id: ids) : scope
  end

  def committed_overdue(open) = open.committed_open.without_internal_use(@account).where(expected_close_at: ...ctx.today)

  def weighted_sql = Arel.sql('amount * COALESCE(probability, 0) / 100.0')

  def stale(filters)
    @stale ||= begin
      ids = seller_ids(filters)
      params = ActionController::Parameters.new(ids ? { assignee_id: ids.first } : {}).permit!
      items = V2::Reports::Cases::PipelineStaleBuilder.new(account: @account, params: params).build[:items]
      visible = ctx.grant.case_tickets(@account.case_tickets).where(id: items.pluck(:id)).pluck(:id, :assignee_id).to_h
      items.select { |i| visible.key?(i[:id]) }.map { |i| i.merge(assignee_id: visible[i[:id]]) }
    end
  end

  def deal(ticket)
    { id: ticket.id, folio: ticket.folio, title: ticket.title, assignee_name: ticket.assignee&.name, assignee_id: ticket.assignee_id,
      stage: ticket.case_type_column&.label, amount: ticket.amount&.to_f, currency: ticket.currency }
  end

  def number_rows(counts, currency: nil)
    counts.map { |label, value| { label: label || I18n.t('bi.no_stage'), value: value.to_f.round(2), currency: currency } }
          .sort_by { |row| -row[:value] }
  end
end
