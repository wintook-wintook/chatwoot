# frozen_string_literal: true

# Plan-Organizador-Sectores F2 · C-RENTAB — lo que deja cada cliente (la organización o, sin ella, el contacto) en
# uno o varios meses:
#   ingreso  contratos activos llevados al mes (cantidad × precio según su «cada cuánto») × meses del rango
#            + lo cobrable de sus horas (BillableHours::Report, si la cuenta tiene :billable_hours)
#   costo    todas las horas que se le dedicaron (case_time_entries de sus casos + actividad sin caso) × costo por
#            hora de la cuenta (accounts.custom_attributes['kontrolya']['hourly_cost'])
#   margen   ingreso − costo, y su % sobre el ingreso
#
#   Profitability::Report.new(account, from: '2026-10', to: '2026-11').call
#   → { from:, to:, months:, hourly_cost:, currency:, rows: [{ key, organization, contact, contracts, billable, income,
#        minutes, hours, cost, margin, margin_pct, loss }], totals: {...} }
class Profitability::Report
  MAX_MONTHS = 12
  PER_MONTH = { 'day' => 365.0 / 12, 'week' => 52.0 / 12, 'month' => 1.0, 'year' => 1.0 / 12 }.freeze

  def self.hourly_cost(account) = account.custom_attributes.to_h.dig(Kontrolya::Capabilities::KEY, 'hourly_cost').to_d

  def self.save_cost!(account, value)
    attrs = account.custom_attributes.to_h
    data = attrs[Kontrolya::Capabilities::KEY].to_h.merge('hourly_cost' => value.to_d.round(2).to_f)
    account.update!(custom_attributes: attrs.merge(Kontrolya::Capabilities::KEY => data))
  end

  def initialize(account, from: nil, to: nil)
    @account = account
    @from = month_start(from) || Date.current.beginning_of_month
    @to = [month_start(to) || @from, @from].max
    @to = @from.advance(months: MAX_MONTHS - 1) if months_between > MAX_MONTHS
  end

  def call
    grouped = Hash.new { |h, k| h[k] = { contracts: BigDecimal('0'), billable: BigDecimal('0'), minutes: 0 } }
    add_contracts(grouped)
    add_billable(grouped)
    add_time(grouped)
    internal = @account.internal_org_ids.map { |id| "org-#{id}" } # «Uso interno»: no es un cliente
    rows = grouped.except(*internal).map { |key, data| row(key, data) }.sort_by { |r| r[:margin] }
    { from: @from.strftime('%Y-%m'), to: @to.strftime('%Y-%m'), months: months_between, hourly_cost: cost_per_hour.to_f,
      currency: 'MXN', rows: rows, totals: totals(rows) }
  end

  private

  def month_start(value)
    Date.strptime(value.to_s, '%Y-%m')
  rescue ArgumentError
    nil
  end

  def months_between = ((@to.year * 12) + @to.month) - ((@from.year * 12) + @from.month) + 1

  def period_end = @to.end_of_month

  def range = @from.in_time_zone.beginning_of_day..period_end.in_time_zone.end_of_day

  def cost_per_hour = @cost_per_hour ||= self.class.hourly_cost(@account)

  def client_key(organization_id, contact_id)
    return "org-#{organization_id}" if organization_id
    return "contact-#{contact_id}" if contact_id

    nil
  end

  # Cada mes del rango en que el contrato estuvo vigente suma lo que cuesta al mes.
  def add_contracts(grouped)
    contracts.each do |contract|
      key = client_key(contract.organization_id || contract.contact&.organization_id, contract.contact_id)
      next unless key

      grouped[key][:contracts] += monthly(contract) * active_months(contract)
      remember(grouped[key], contract.organization || contract.contact&.organization, contract.contact)
    end
  end

  def contracts
    @account.contracts.active.where('starts_on <= ?', period_end)
            .where('ends_on IS NULL OR ends_on >= ? OR auto_renew', @from).includes(:organization, contact: :organization)
  end

  def monthly(contract) = (contract.amount * PER_MONTH.fetch(contract.unit, 1.0).to_d / contract.every).round(2)

  def active_months(contract)
    first = [contract.starts_on.beginning_of_month, @from].max
    last = contract.ends_on && !contract.auto_renew ? [contract.ends_on.beginning_of_month, @to].min : @to
    last < first ? 0 : ((last.year * 12) + last.month) - ((first.year * 12) + first.month) + 1
  end

  def add_billable(grouped)
    return unless @account.capability?(:billable_hours)

    months.each do |month|
      BillableHours::Report.new(@account, month: month).rows.each do |r|
        grouped[r[:key]][:billable] += r[:amount].to_d
        grouped[r[:key]][:organization] ||= r[:organization]
        grouped[r[:key]][:contact] ||= r[:contact]
      end
    end
  end

  def months = (0...months_between).map { |i| @from.advance(months: i).strftime('%Y-%m') }

  def add_time(grouped)
    entries.each do |entry|
      ticket = entry.case_ticket
      add_minutes(grouped, ticket, entry.minutes) if ticket
    end
    activities.each { |report| add_minutes(grouped, report, report.minutes) }
  end

  # source: el caso o la actividad (su organización o, sin ella, la de su contacto).
  def add_minutes(grouped, source, minutes)
    contact = source.contact
    organization = source.organization || contact&.organization
    key = client_key(organization&.id, contact&.id)
    return unless key

    grouped[key][:minutes] += minutes.to_i
    remember(grouped[key], organization, contact)
  end

  def entries
    CaseTimeEntry.where(account_id: @account.id, started_at: range).where.not(minutes: nil)
                 .includes(case_ticket: [:organization, { contact: :organization }])
  end

  def activities
    @account.task_reports.closed.where(case_ticket_id: nil, closed_at: range).where('minutes > 0')
            .includes(:organization, contact: :organization)
  end

  def remember(data, organization, contact)
    data[:organization] ||= organization&.slice(:id, :name)
    data[:contact] ||= contact&.slice(:id, :name)
  end

  def row(key, data)
    income = data[:contracts] + data[:billable]
    hours = (data[:minutes] / 60.0).round(2)
    cost = (cost_per_hour * hours.to_d).round(2)
    data.slice(:organization, :contact, :minutes)
        .merge(key: key, contracts: data[:contracts].to_f, billable: data[:billable].to_f, hours: hours, cost: cost.to_f)
        .merge(result(income, income - cost))
  end

  def result(income, margin)
    { income: income.to_f, margin: margin.to_f, loss: margin.negative?,
      margin_pct: income.positive? ? (margin / income * 100).round(1).to_f : nil }
  end

  def totals(rows)
    income = rows.sum { |r| r[:income] }
    margin = rows.sum { |r| r[:margin] }
    { income: income.round(2), cost: rows.sum { |r| r[:cost] }.round(2), hours: rows.sum { |r| r[:hours] }.round(2),
      margin: margin.round(2), margin_pct: income.positive? ? (margin / income * 100).round(1) : nil,
      losses: rows.count { |r| r[:loss] } }
  end
end
