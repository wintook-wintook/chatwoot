# frozen_string_literal: true

# Tablero de control — servicio: casos que no son de ventas, abiertos (foto) y cerrados en el periodo. Los que el
# usuario ve (Access::Grant#case_tickets).
class Bi::Datasets::Service < Bi::Datasets::Base
  def measure(metric, range, filters)
    case metric.key
    when 'service.open_cases' then number(open_cases(filters).count)
    when 'service.closed_cases' then number(closed(range, filters).count)
    end
  end

  def breakdown(metric, dim, range, filters)
    scope = metric.key == 'service.open_cases' ? open_cases(filters) : closed(range, filters)
    return by_user(scope.group(:assignee_id).count) unless dim == 'type'

    names = @account.case_types.pluck(:id, :name).to_h
    scope.group(:case_type_id).count.map { |id, n| { id: id, label: names[id] || I18n.t('bi.no_type'), value: n } }.sort_by { |r| -r[:value] }
  end

  private

  def scope(filters)
    tickets = ctx.grant.case_tickets(@account.case_tickets).non_commercial
    ids = seller_ids(filters, :service)
    ids ? tickets.where(assignee_id: ids) : tickets
  end

  def open_cases(filters) = scope(filters).where(status: CaseTicket::PENDING_STATUSES)

  def closed(range, filters) = scope(filters).where(closed_at: range)
end
