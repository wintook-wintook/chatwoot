# frozen_string_literal: true

# Tablero de control — cobranza (Receivables::Overview): cartera total y vencida (sin lo de uso interno), lo cobrado,
# las promesas incumplidas y quién debe. Solo el Administrador, como la pantalla de Cobranza.
class Bi::Datasets::Collections < Bi::Datasets::Base
  def measure(metric, range, _filters)
    case metric.key
    when 'collections.overdue_amount' then money(overdue.group(:currency).sum(:balance))
    when 'collections.open_amount' then money(open_balance.group(:currency).sum(:balance))
    when 'collections.collected' then money(collected(range))
    when 'collections.broken_promises' then number(@account.payment_promises.where(status: 'broken',
                                                                                   promised_on: range.begin.to_date..range.end.to_date).count)
    when 'collections.overdue_customers' then number(overdue.distinct.count(:receivable_customer_id))
    end
  end

  def breakdown(metric, _dim, _range, _filters)
    scope = metric.key == 'collections.open_amount' ? open_balance : overdue
    customers(scope).map { |r| r.slice(:id, :label, :value, :currency, :path) }
  end

  def rows(_metric, _filters)
    customers(overdue).first(LIST_LIMIT)
  end

  private

  def open_balance = Receivables::Overview.external(@account, @account.receivables.open_balance)

  def overdue = open_balance.where(due_on: ...ctx.today)

  def broken(range) = @account.payment_promises.where(status: 'broken', promised_on: range.begin.to_date..range.end.to_date)

  def collected(range)
    ReceivableEvent.where(account_id: @account.id, kind: %w[payment paid], created_at: range)
                   .joins(:receivable).group('receivables.currency').sum(:amount)
  end

  def customers(scope)
    sums = scope.where(currency: ctx.main_currency).group(:receivable_customer_id).sum(:balance)
    oldest = scope.group(:receivable_customer_id).minimum(:due_on)
    info = @account.receivable_customers.where(id: sums.keys).pluck(:id, :name, :organization_id, :contact_id, :collector_id)
                   .to_h { |id, *rest| [id, rest] }
    rows = sums.map { |id, balance| customer_row(id, balance, info[id], oldest[id]) }
    rows.sort_by { |r| -r[:value] }
  end

  def customer_row(id, balance, (name, org, contact, collector), oldest)
    days = oldest ? (ctx.today - oldest).to_i : nil
    { id: id, label: name, value: balance.to_f.round(2), currency: ctx.main_currency, detail: days && I18n.t('bi.overdue_days', n: days),
      path: client_path(org, contact), organization_id: org, contact_id: contact, assignee_id: collector }
  end

  def client_path(org, contact)
    return "#{base_path}/organizations/#{org}" if org
    return "#{base_path}/contacts/#{contact}" if contact

    "#{base_path}/collections"
  end
end
