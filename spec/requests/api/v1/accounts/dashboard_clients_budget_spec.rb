# frozen_string_literal: true

require 'rails_helper'

# 2026-12-17: Presupuesto y Dashboard de clientes cuentan como el Dashboard de ventas: sin Uso interno y con el mes de quien mira.
RSpec.describe 'Presupuesto y Dashboard de clientes' do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:headers) { admin.create_new_auth_token }
  let(:mexico) { 'America/Mexico_City' }

  def fetch(path, params) = get("/api/v1/accounts/#{account.id}/#{path}", params: params, headers: headers) && response.parsed_body

  it 'lo ganado el 30 de noviembre en la noche es de noviembre también en Presupuesto' do
    type = account.case_types.create!(name: 'Venta ZZ', case_class: :commercial)
    ticket = CaseTicket.create!(account: account, contact: create(:contact, account: account), case_type: type, title: 'ZZ', origin: :manual,
                                amount: 100, currency: 'MXN', assignee: admin)
    ticket.update_columns(status: CaseTicket.statuses[:closed], outcome: CaseTicket.outcomes[:won], outcome_at: Time.utc(2026, 12, 1, 3)) # rubocop:disable Rails/SkipsModelValidations
    actual = ->(month) { fetch('sales_budgets/report', from: month, to: month, currency: 'MXN', timezone: mexico)['totals']['actual'].to_f }
    expect([actual.call('2026-11'), actual.call('2026-12')]).to eq([100.0, 0.0])
  end

  it 'la propia empresa no es prospecto ni cliente' do
    account.organizations.create!(name: 'Cliente')
    account.organizations.create!(name: 'Mi empresa', internal_use: true)
    totals = fetch('organizations/metrics', timezone: mexico)['totals']
    expect(totals['prospect'] + totals['customer']).to eq(1)
  end

  it 'Cotizaciones: lo decidido es del período que se pide; sin período, los últimos 90 días' do
    contact = create(:contact, account: account)
    [5, 40].each do |days|
      quote = Quotes::Builder.new(account, admin).create!({ contact_id: contact.id })
      quote.update_columns(status: Quote.statuses[:won], total: 100, currency: 'MXN', decided_at: days.days.ago, assignee_id: admin.id) # rubocop:disable Rails/SkipsModelValidations
    end
    month = fetch('quotes/summary', since: 30.days.ago.to_i, until: Time.current.to_i)
    expect(month).to include('won_count' => 1, 'decided_count' => 1, 'acceptance_rate' => 100)
    expect(month['by_assignee'].sole).to include('quotes' => 1, 'won' => 1)
    expect(fetch('quotes/summary', {})['won_count']).to eq(2)
  end
end
