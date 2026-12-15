# frozen_string_literal: true

# Tablero de control — ventas: lo ganado, tratos, ticket, tasa de cierre, ciclo, avance contra la meta, utilidad y
# perdidas. Lo ganado sale de Sales::Actuals (sin IVA, por trato: el mismo número que el Presupuesto de ventas y que
# Dali); la tasa y el ciclo con la misma regla que Sales::Insights. Los desgloses en Bi::Datasets::SalesBreakdowns.
class Bi::Datasets::Sales < Bi::Datasets::Base
  include Bi::Datasets::SalesBreakdowns

  MEASURES = { 'sales.won_amount' => :won_measure, 'sales.won_deals' => :deals_measure, 'sales.avg_ticket' => :ticket_measure,
               'sales.win_rate' => :win_rate_measure, 'sales.cycle_days' => :cycle_measure,
               'sales.budget_progress' => :budget_measure, 'sales.margin' => :margin_measure,
               'sales.lost_by_reason' => :lost_measure }.freeze

  def measure(metric, range, filters)
    send(MEASURES.fetch(metric.key), range, seller_ids(filters))
  end

  def goal(metric, range, filters)
    return unless metric.key == 'sales.won_amount'

    amount = budget(range, seller_ids(filters))
    amount.positive? ? amount : nil
  end

  private

  def won_measure(range, ids) = money(won(range, ids))

  def deals_measure(range, ids) = number(actuals(range, ids).size)

  def ticket_measure(range, ids)
    money(actuals(range, ids).group_by { |r| r[:currency] }.transform_values { |list| list.sum { |r| r[:amount] } / list.size })
  end

  def win_rate_measure(range, ids)
    scope = scoped(decided(range), ids)
    won = scope.outcome_won.count
    number(percent(won, won + scope.outcome_lost.count))
  end

  def cycle_measure(range, ids)
    rows = scoped(commercial.outcome_won.where(outcome_at: range), ids).pluck(:created_at, :outcome_at)
    number(rows.empty? ? nil : (rows.sum { |c, o| (o - c) / 1.day } / rows.size).round(1))
  end

  def budget_measure(range, ids) = number(percent(won(range, ids)[ctx.main_currency], budget(range, ids)))

  def margin_measure(range, ids) = money(margin_scope(range, ids).group('quotes.currency').sum(margin_sql))

  def lost_measure(range, ids) = number(scoped(decided(range).outcome_lost, ids).count)

  def actuals(range, ids) = (@actuals ||= {})[[range, ids]] ||= Sales::Actuals.new(account: @account, range: range, user_ids: ids).rows

  def won(range, ids)
    actuals(range, ids).group_by { |r| r[:currency] }.transform_values { |list| list.sum { |r| r[:amount] } }
  end

  def commercial = @account.case_tickets.commercial

  def scoped(scope, ids) = ids ? scope.where(assignee_id: ids) : scope

  def decided(range) = commercial.where(outcome_at: range)

  # La meta del periodo (renglones solo con vendedor, como el Presupuesto), en la moneda principal.
  def budget(range, ids)
    lines = @account.sales_budget_lines.seller_only.where(currency: ctx.main_currency,
                                                          period: range.begin.to_date.beginning_of_month..range.end.to_date)
    lines = lines.where(user_id: ids) if ids
    lines.sum(:amount).to_f
  end

  def won_quotes(range, ids)
    quotes = @account.quotes.won.where(decided_at: range)
    ids ? quotes.where(assignee_id: ids) : quotes
  end

  def margin_scope(range, ids)
    QuoteItem.joins(:quote).merge(won_quotes(range, ids)).where.not(unit_cost: nil)
  end

  NET_SQL = 'quote_items.quantity * quote_items.unit_price * (1 - quote_items.discount_percent / 100)'

  def margin_sql = Arel.sql("#{NET_SQL} - quote_items.unit_cost * quote_items.quantity")

  def net_sql = Arel.sql(NET_SQL)
end
