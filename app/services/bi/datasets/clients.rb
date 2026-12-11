# frozen_string_literal: true

# Tablero de control — clientes: altas de prospectos y clientes (como el Dashboard de clientes, sobre las
# organizaciones que el usuario ve) y los clientes que dejaron de comprar (2+ compras y la última hace más de 60 días,
# con lo ganado de Sales::Actuals).
class Bi::Datasets::Clients < Bi::Datasets::Base
  LAPSED_DAYS = 60
  HISTORY_MONTHS = 24

  def measure(metric, range, filters)
    case metric.key
    when 'clients.new_customers' then number(organizations(filters).where(became_customer_at: range).count)
    when 'clients.new_prospects' then number(organizations(filters).where(became_prospect_at: range).count)
    when 'clients.lapsed' then number(lapsed(filters).size)
    end
  end

  def breakdown(metric, _dim, range, filters)
    return by_user(lapsed(filters).group_by { |r| r[:user_id] }.transform_values(&:size)) if metric.key == 'clients.lapsed'

    column = metric.key == 'clients.new_customers' ? :became_customer_at : :became_prospect_at
    by_user(organizations(filters).where(column => range).group(:owner_id).count)
  end

  def rows(_metric, filters)
    lapsed(filters).first(LIST_LIMIT).map do |r|
      { label: r[:name], detail: I18n.t('bi.lapsed_detail', days: r[:days], deals: r[:deals]), value: r[:amount], currency: r[:currency],
        path: r[:path], assignee_id: r[:user_id], organization_id: r[:organization_id], contact_id: r[:contact_id] }
    end
  end

  private

  def organizations(filters)
    scope = if ctx.grant.own?(:clients)
              @account.organizations.where(owner_id: ctx.user&.id)
            else
              @account.organizations
            end
    seller = filters.to_h['seller_id']
    scope = scope.where(owner_id: seller) if seller.present? && !ctx.grant.own?(:clients)
    scope.where.not(id: @account.internal_org_ids)
  end

  # Un renglón por cliente con su historia de compras (moneda principal).
  def lapsed(filters)
    @lapsed ||= begin
      grouped = history(filters).group_by { |r| r[:organization_id] ? [:org, r[:organization_id]] : [:contact, r[:contact_id]] }
      known = grouped.reject { |(_, id), _| id.nil? }
      names(known.filter_map { |key, items| lapsed_row(key, items) }).sort_by { |r| -r[:amount] }
    end
  end

  def history(filters)
    range = (ctx.today - HISTORY_MONTHS.months).beginning_of_day.in_time_zone(ctx.zone)..Time.current
    rows = Sales::Actuals.new(account: @account, range: range, user_ids: seller_ids(filters), currency: ctx.main_currency).rows
    rows.reject { |r| @account.internal_org_ids.include?(r[:organization_id]) }
  end

  def lapsed_row((kind, id), items)
    return if items.size < 2

    last = items.max_by { |r| r[:at] }
    days = (ctx.today - last[:at].in_time_zone(ctx.zone).to_date).to_i
    return if days <= LAPSED_DAYS

    { kind => id }.transform_keys { |k| k == :org ? :organization_id : :contact_id }
                  .merge(days: days, deals: items.size, amount: items.sum { |r| r[:amount] }.to_f.round(2),
                         currency: last[:currency], user_id: last[:user_id])
  end

  def names(list)
    orgs = @account.organizations.where(id: list.filter_map { |r| r[:organization_id] }).pluck(:id, :name).to_h
    people = @account.contacts.where(id: list.filter_map { |r| r[:contact_id] }).pluck(:id, :name).to_h
    list.map do |r|
      org = r[:organization_id]
      r.merge(name: (org ? orgs[org] : people[r[:contact_id]]) || I18n.t('bi.no_client'),
              path: org ? "#{base_path}/organizations/#{org}" : "#{base_path}/contacts/#{r[:contact_id]}")
    end
  end
end
