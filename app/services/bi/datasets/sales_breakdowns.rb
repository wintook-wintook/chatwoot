# frozen_string_literal: true

# Tablero de control — los desgloses de ventas (Bi::Datasets::Sales): por vendedor, cliente, producto y motivo de
# pérdida, en la moneda principal.
module Bi::Datasets::SalesBreakdowns
  PER_SELLER = %w[sales.win_rate sales.cycle_days sales.budget_progress sales.lost_by_reason].freeze

  def breakdown(metric, dim, range, filters)
    ids = seller_ids(filters)
    case dim
    when 'reason' then reason_rows(range, ids)
    when 'product' then product_rows(metric, range, ids)
    when 'client' then client_rows(metric, range, ids)
    else seller_rows(metric, range, ids)
    end
  end

  private

  def seller_rows(metric, range, ids)
    return per_seller(metric, range, ids) if PER_SELLER.include?(metric.key)
    return main_only(margin_scope(range, ids).group('quotes.assignee_id', 'quotes.currency').sum(margin_sql)) if metric.key == 'sales.margin'

    grouped = main_actuals(range, ids).group_by { |r| r[:user_id] }
    by_user(grouped.transform_values { |list| actual_value(metric, list) }, currency: money_currency(metric))
  end

  # Las que no se suman: se calcula la métrica para cada vendedor.
  def per_seller(metric, range, ids)
    people = ids || commercial.where(outcome_at: range).distinct.pluck(:assignee_id).compact
    people |= @account.sales_budget_lines.seller_only.distinct.pluck(:user_id) if metric.key == 'sales.budget_progress' && ids.nil?
    by_user(people.index_with { |id| measure(metric, range, { 'seller_id' => id })[:value] }.compact)
  end

  def main_actuals(range, ids) = actuals(range, ids).select { |r| r[:currency] == ctx.main_currency }

  def client_rows(metric, range, ids)
    grouped = main_actuals(range, ids).group_by { |r| r[:organization_id] ? [:org, r[:organization_id]] : [:contact, r[:contact_id]] }
    names = client_names(grouped.keys)
    rows = grouped.map do |(kind, id), list|
      { id: id, label: names[[kind, id]] || I18n.t('bi.no_client'), value: actual_value(metric, list).to_f.round(2),
        currency: money_currency(metric), path: kind == :org ? "#{base_path}/organizations/#{id}" : "#{base_path}/contacts/#{id}" }
    end
    rows.sort_by { |row| -row[:value] }
  end

  def client_names(keys)
    orgs = @account.organizations.where(id: keys.select { |k, _| k == :org }.map(&:last)).pluck(:id, :name)
    people = @account.contacts.where(id: keys.select { |k, _| k == :contact }.map(&:last)).pluck(:id, :name)
    orgs.to_h.transform_keys { |id| [:org, id] }.merge(people.to_h.transform_keys { |id| [:contact, id] })
  end

  def actual_value(metric, list)
    case metric.key
    when 'sales.won_deals' then list.size
    when 'sales.avg_ticket' then list.sum { |r| r[:amount] } / list.size
    else list.sum { |r| r[:amount] }
    end
  end

  def money_currency(metric) = metric.money? ? ctx.main_currency : nil

  # Por producto: de las cotizaciones ganadas en el periodo (lo ganado sin cotización no tiene productos), con la meta
  # del presupuesto por producto si la hay.
  def product_rows(metric, range, ids)
    scope = QuoteItem.joins(:quote).merge(won_quotes(range, ids)).where(quotes: { currency: ctx.main_currency })
    scope = scope.where.not(unit_cost: nil) if metric.key == 'sales.margin'
    sums = scope.group(:catalog_item_id, :description).sum(metric.key == 'sales.margin' ? margin_sql : net_sql)
    budgets = product_budgets(range)
    rows = sums.map { |(item_id, label), value| product_row(item_id, label, value, budgets[item_id]) }
    rows.sort_by { |row| -row[:value] }
  end

  def product_row(item_id, label, value, goal)
    { id: item_id, label: label, value: value.to_f.round(2), currency: ctx.main_currency, goal: goal }.compact
  end

  # Presupuesto por producto (los renglones con catalog_item_id).
  def product_budgets(range)
    @account.sales_budget_lines.where(currency: ctx.main_currency, period: range.begin.to_date.beginning_of_month..range.end.to_date)
            .where.not(catalog_item_id: nil).group(:catalog_item_id).sum(:amount).transform_values(&:to_f)
  end

  def reason_rows(range, ids)
    counts = scoped(decided(range).outcome_lost, ids).group(:outcome_reason_id).count
    names = CaseOutcomeReason.where(id: counts.keys.compact).pluck(:id, :label).to_h
    counts.map { |id, count| { id: id, label: names[id] || I18n.t('bi.no_reason'), value: count } }.sort_by { |row| -row[:value] }
  end

  def main_only(sums)
    main = sums.select { |(_, currency), _| currency == ctx.main_currency }.transform_keys(&:first)
    by_user(main, currency: ctx.main_currency)
  end
end
