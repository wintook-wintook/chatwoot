# frozen_string_literal: true

# Informes › Venta en ruta: efectividad por vendedor (visitas, con pedido, no compró y por qué, lo vendido) y los
# repartos por chofer (entregas, cobrado y diferencias de efectivo al liquidar) del periodo.
class RouteSales::Report
  def initialize(account, from:, to:)
    @account = account
    @from = from
    @to = to
  end

  def call
    { from: @from, to: @to, sellers: sellers, drivers: drivers }
  end

  private

  def sellers
    visits = @account.route_visits.where(visit_on: @from..@to).includes(:user, :quote).group_by(&:user)
    visits.map { |user, list| seller_row(user, list) }.sort_by { |r| -r[:sold] }
  end

  # Viáticos del periodo (Control de viáticos), por vendedor (user_id) o chofer (contact_id).
  def expenses(column)
    return {} unless @account.capability?(:travel_expenses)

    @expenses ||= {}
    @expenses[column] ||= @account.travel_expenses.counted.where(spent_on: @from..@to).where.not(column => nil)
                                  .group(column).sum(:amount).transform_values(&:to_f)
  end

  def seller_row(user, list)
    ordered = list.select { |v| v.status == 'ordered' }
    { user: user.name, expenses: expenses(:user_id)[user.id].to_f, visits: list.size, ordered: ordered.size,
      no_sale: list.count { |v| v.status == 'no_sale' },
      effectiveness: (ordered.size * 100.0 / list.size).round, sold: ordered.sum { |v| v.quote&.total.to_f },
      reasons: list.filter_map(&:no_sale_reason).tally }
  end

  def drivers
    runs = @account.delivery_runs.where(run_on: @from..@to).includes(:driver, :customer_asset, stops: :quote)
    runs.group_by(&:driver).map { |driver, list| driver_row(driver, list.map { |run| RouteSales::Runs.summary(run) }) }
  end

  def driver_row(driver, sums)
    total = ->(key) { sums.sum { |s| s[key].to_f } }
    { driver: driver&.name, expenses: expenses(:contact_id)[driver&.id].to_f, runs: sums.size, orders: total[:orders].to_i,
      delivered: total[:delivered].to_i,
      partial: total[:partial].to_i, returned: total[:returned].to_i, cash: total[:cash], difference: total[:difference] }
  end
end
