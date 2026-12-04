# frozen_string_literal: true

# «Horas por cobrar» (F1.3, C-HORAS-COBR): lo cobrable de un mes, por cliente (la organización o, sin ella, el
# contacto), con su desglose por caso y el monto = horas × tarifa (BillableHours.rate).
# Salen de dos lados sin contar doble:
#   · case_time_entries billing 'billable' (cronómetro, a mano, visitas y los reportes con caso, que crean su entrada)
#   · task_reports billing 'billable' sin caso (actividad reportada de un contacto u organización)
#
#   BillableHours::Report.new(account, month: '2026-11', user: nil).rows
#   → [{ key: 'org-3', organization: {id,name}, contact: {id,name}, minutes:, hours:, rate:, amount:, currency:,
#        cases: [{ id, folio, title, minutes }], activity_minutes: }]
class BillableHours::Report
  def initialize(account, month: nil)
    @account = account
    @from = month_start(month)
    @to = @from.end_of_month
  end

  attr_reader :from

  def month = @from.strftime('%Y-%m')

  def rows
    grouped = Hash.new { |h, k| h[k] = { minutes: 0, cases: {}, activity_minutes: 0 } }
    entries.each { |entry| add_entry(grouped, entry) }
    activities.each { |report| add_activity(grouped, report) }
    grouped.map { |key, data| row(key, data) }.sort_by { |r| -r[:amount] }
  end

  # Lo de un solo cliente (para armar su cotización).
  def row_for(organization_id: nil, contact_id: nil)
    key = organization_id.present? ? "org-#{organization_id}" : "contact-#{contact_id}"
    rows.find { |r| r[:key] == key }
  end

  private

  def month_start(month)
    Date.strptime(month.to_s, '%Y-%m')
  rescue ArgumentError
    Date.current.beginning_of_month
  end

  def range = @from.in_time_zone.beginning_of_day..@to.in_time_zone.end_of_day

  def entries
    CaseTimeEntry.where(account_id: @account.id, billing: 'billable', started_at: range).where.not(minutes: nil)
                 .includes(case_ticket: %i[contact organization])
  end

  def activities
    @account.task_reports.closed.where(billing: 'billable', case_ticket_id: nil, closed_at: range).where('minutes > 0')
            .includes(:contact, :organization)
  end

  def client_key(organization, contact)
    return "org-#{organization.id}" if organization
    return "contact-#{contact.id}" if contact

    nil
  end

  def add_entry(grouped, entry)
    ticket = entry.case_ticket
    key = client_key(ticket&.organization, ticket&.contact)
    return unless key

    data = grouped[key]
    remember(data, ticket.organization, ticket.contact)
    data[:minutes] += entry.minutes.to_i
    row = data[:cases][ticket.id] ||= { id: ticket.id, folio: ticket.folio, title: ticket.title, minutes: 0 }
    row[:minutes] += entry.minutes.to_i
  end

  def add_activity(grouped, report)
    organization = report.organization || report.contact&.organization
    key = client_key(organization, report.contact)
    return unless key

    data = grouped[key]
    remember(data, organization, report.contact)
    data[:minutes] += report.minutes.to_i
    data[:activity_minutes] += report.minutes.to_i
  end

  def remember(data, organization, contact)
    data[:organization] ||= organization
    data[:contact] ||= contact
  end

  def row(key, data)
    organization = data[:organization]
    hours = (data[:minutes] / 60.0).round(2)
    rate = BillableHours.rate(@account, organization)
    { key: key, organization: organization&.slice(:id, :name), contact: data[:contact]&.slice(:id, :name),
      minutes: data[:minutes], hours: hours, rate: rate.to_f, amount: (rate * hours.to_d).round(2).to_f, currency: currency,
      rate_source: organization&.hourly_rate.present? ? 'client' : 'catalog',
      cases: data[:cases].values.sort_by { |c| -c[:minutes] }, activity_minutes: data[:activity_minutes] }
  end

  def currency = @currency ||= BillableHours.item(@account)&.currency || 'MXN'
end
