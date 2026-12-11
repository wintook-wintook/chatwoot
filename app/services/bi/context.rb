# frozen_string_literal: true

# Tablero de control — quién pregunta: la cuenta, el usuario, sus permisos (Access::Grant) y su zona. Cada número se
# calcula con esto: el vendedor con «solo lo suyo» ve lo suyo aunque el tablero sea de todos.
class Bi::Context
  attr_reader :account, :user, :grant, :zone

  def self.for(account, user, zone: nil)
    account_user = account.account_users.find_by(user_id: user&.id)
    new(account: account, user: user, grant: Access::Grant.for(account_user), zone: zone)
  end

  def initialize(account:, user:, grant:, zone: nil)
    @account = account
    @user = user
    @grant = grant
    @zone = zone || Time.zone
  end

  delegate :admin?, to: :grant

  def see_amounts? = grant.can?(:see_amounts)

  # Con «solo lo suyo» en el área: solo él. Si no, el vendedor que pidió (filtro) o todos (nil).
  def user_ids(area, seller_id = nil)
    return [user.id] if user && grant.own?(area)
    return nil if seller_id.blank?

    [account.users.find(seller_id).id]
  end

  def today = Time.current.in_time_zone(zone).to_date

  # La moneda principal: la del presupuesto, si no la más usada en las oportunidades, si no MXN.
  def main_currency
    @main_currency ||= account.sales_budget_lines.order(period: :desc).pick(:currency) ||
                       account.case_tickets.where.not(currency: nil).group(:currency).count.max_by(&:last)&.first || 'MXN'
  end

  # Con el idioma: las etiquetas («Sin vendedor», motivos) se guardan ya traducidas.
  def cache_key = "#{account.id}:#{user&.id}:#{grant.role_key}:#{I18n.locale}"
end
