# frozen_string_literal: true

require 'rails_helper'

# 2026-12-17: la misma cifra dice lo mismo en todas las pantallas (Dashboard, Lista y Mi negocio) y «hoy» es el del usuario.
RSpec.describe 'Dashboards que cuadran' do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:contact) { create(:contact, account: account) }
  let(:headers) { admin.create_new_auth_token }
  let(:tickets_url) { "/api/v1/accounts/#{account.id}/case_tickets" }
  let(:reports_url) { "/api/v2/accounts/#{account.id}/case_reports" }
  let(:support) { account.case_types.create!(name: 'Soporte ZZ', case_class: :support) }
  let(:sales) { account.case_types.create!(name: 'Venta ZZ', case_class: :commercial) }
  let(:mexico) { 'America/Mexico_City' }

  def ticket(type, attrs = {}, columns = {})
    t = CaseTicket.create!({ account: account, contact: contact, case_type: type, title: 'ZZ', origin: :manual }.merge(attrs))
    t.update_columns(columns) if columns.any? # rubocop:disable Rails/SkipsModelValidations
    t
  end

  def fetch(url, params = {})
    get url, params: params, headers: headers
    response.parsed_body
  end

  def listed(params) = fetch(tickets_url, { internal_use: 'exclude' }.merge(params))['meta']['total_count']

  describe 'Soporte' do
    let(:own) { account.organizations.create!(name: 'Mi empresa', internal_use: true) }

    before do
      ticket(support)
      ticket(support, {}, sla_status: CaseTicket.sla_statuses[:overdue])
      ticket(support, organization: own)
      # Creado hace dos meses y resuelto hoy en 2 días de trabajo: cuenta como resuelto del período.
      ticket(support, {}, created_at: 60.days.ago, resolved_at: 58.days.ago + 58.days, status: CaseTicket.statuses[:resolved],
                          sla_status: CaseTicket.sla_statuses[:overdue])
    end

    it 'abiertos y vencidos: igual en el Dashboard, la Lista y Mi negocio, sin resueltos ni Uso interno' do
      summary = fetch("#{tickets_url}/metrics")['summary']
      business = fetch("#{reports_url}/business_summary")['support']
      expect([summary['total_open'], business['open_count'], listed(case_class: 'support', status: 'pending')]).to eq([2, 2, 2])
      expect([summary['sla_overdue'], business['sla_overdue'],
              listed(case_class: 'support', status: 'pending', sla_status: 'overdue')]).to eq([1, 1, 1])
    end

    it 'lo resuelto cuenta por el día en que se resolvió, no por el que se creó' do
      summary = fetch("#{tickets_url}/metrics")['summary']
      expect(summary).to include('total' => 2, 'resolved_this_period' => 1, 'sla_compliance_rate' => 0.0)
      expect(summary['avg_resolution_minutes'].to_f / 1440).to be_within(0.1).of(60)
      expect(response.parsed_body['daily'].sum { |d| d['resolved'] }).to eq(1)
    end
  end

  # 20:00 del 16 en México = 02:00 del 17 en UTC.
  it '«hoy» es el de quien mira: a las 8 de la noche lo que vence hoy no sale vencido' do
    travel_to Time.utc(2026, 12, 17, 2) do
      ticket(sales, { amount: 100, currency: 'MXN', expected_close_at: Date.new(2026, 12, 16), committed_at: Time.current })
      overdue = ->(params) { fetch("#{reports_url}/pipeline", params)['summary']['commitments']['overdue'] }
      expect(overdue.call({}).size).to eq(1)
      expect(overdue.call(timezone: mexico)).to be_empty
      expect(overdue.call(timezone: 'No/Existe').size).to eq(1)
      expect(fetch(tickets_url, case_class: 'commercial', timezone: mexico)['meta']['alert_count']).to eq(0)
    end
  end

  it 'mes a mes: lo ganado el 30 en la noche es de noviembre' do
    travel_to Time.utc(2026, 12, 17, 18) do
      ticket(sales, { amount: 100, currency: 'MXN' }, status: CaseTicket.statuses[:closed], outcome: CaseTicket.outcomes[:won],
                                                      outcome_at: Time.utc(2026, 12, 1, 3))
      months = fetch("#{reports_url}/pipeline_monthly", timezone: mexico)['months'].to_h { |m| [m['month'], m['won_count']] }
      expect(months.slice('2026-11', '2026-12')).to eq('2026-11' => 1, '2026-12' => 0)
    end
  end

  it 'Mi negocio: lo vendido y su comparación salen de la misma cuenta, sin Uso interno' do
    now = Time.current
    won = { status: CaseTicket.statuses[:closed], outcome: CaseTicket.outcomes[:won] }
    own = account.organizations.create!(name: 'Mi empresa', internal_use: true)
    ticket(sales, { amount: 500, currency: 'MXN' }, won.merge(outcome_at: now - 1.day))
    ticket(sales, { amount: 900, currency: 'MXN', organization: own }, won.merge(outcome_at: now - 1.day))
    ticket(sales, { amount: 300, currency: 'MXN' }, won.merge(outcome_at: now - 12.days))
    params = { since: (now - 10.days).to_i, until: now.to_i, prev_since: (now - 20.days).to_i, prev_until: (now - 10.days).to_i }
    body = fetch("#{reports_url}/business_summary", params)['sales']
    expect(body['won_value'].pluck('amount')).to eq([500.0])
    expect(body['previous']['won_value'].pluck('amount')).to eq([300.0])
    expect(fetch("#{reports_url}/pipeline", params)['summary']['won_value'].pluck('amount')).to eq([500.0])
  end
end
