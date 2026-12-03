# frozen_string_literal: true

# Control de viáticos — Reportes: lo gastado en el periodo (sin rechazados) por persona, por tipo y por camión, y para
# cada vendedor lo que vendió (oportunidades ganadas) para ver su gasto contra su venta.
class TravelExpenses::Report
  def initialize(account, from:, to:)
    @account = account
    @from = from
    @to = to
  end

  def call
    scope = @account.travel_expenses.counted.where(spent_on: @from..@to)
    { from: @from, to: @to, total: scope.sum(:amount).to_f, by_person: by_person(scope),
      by_category: scope.group(:category).sum(:amount).transform_values(&:to_f),
      by_asset: by_asset(scope) }
  end

  private

  def by_person(scope)
    sums = scope.group(:user_id, :contact_id).sum(:amount)
    sales = won_by_user(sums.keys.filter_map(&:first))
    rows = sums.map do |(user_id, contact_id), amount|
      { user_id: user_id, contact_id: contact_id, spent: amount.to_f, won: user_id ? sales[user_id].to_f : nil }
    end
    TravelExpenses::Ledger.with_names(@account, rows.map { |r| r.merge(to_reimburse: r[:spent]) })
                          .map { |r| r.except(:to_reimburse) }.sort_by { |r| -r[:spent] }
  end

  # Lo vendido: oportunidades ganadas y, con venta en ruta, sus pedidos (sin cancelados).
  def won_by_user(user_ids)
    won = @account.case_tickets.commercial.where(assignee_id: user_ids, outcome: CaseTicket.outcomes[:won],
                                                 outcome_at: @from.beginning_of_day..@to.end_of_day)
                  .group(:assignee_id).sum(:amount)
    return won unless @account.capability?(:route_sales)

    orders = @account.quotes.orders.where.not(order_status: 'cancelled').where(assignee_id: user_ids)
                     .where(created_at: @from.beginning_of_day..@to.end_of_day).group(:assignee_id).sum(:total)
    won.merge(orders) { |_id, a, b| a + b }
  end

  def by_asset(scope)
    sums = scope.where.not(customer_asset_id: nil).group(:customer_asset_id).sum(:amount)
    names = @account.customer_assets.where(id: sums.keys).to_h { |a| [a.id, a.display_name] }
    sums.map { |id, amount| { asset: names[id], spent: amount.to_f } }.sort_by { |r| -r[:spent] }
  end
end
