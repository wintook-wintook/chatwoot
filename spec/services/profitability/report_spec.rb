# frozen_string_literal: true

require 'rails_helper'

# Plan-Organizador-Sectores F2 · C-RENTAB — ingreso (contratos al mes + horas cobrables) contra horas × costo.
RSpec.describe Profitability::Report do
  let(:account) { create(:account) }
  let(:owner) { create(:user, account: account, role: :administrator) }
  let(:organization) { Organization.create!(account: account, name: 'Abarrotes Luna') }
  let(:contact) { create(:contact, account: account, name: 'Rosa Luna', organization_id: organization.id) }
  let(:other) { create(:contact, account: account, name: 'Sin Iguala') }
  let(:type) { account.contract_types.create!(name: 'Iguala') }
  let(:support) { CaseType.create!(account: account, name: 'Soporte', color: '#3b82f6', case_class: :support) }

  def log(person, minutes, billing: nil)
    ticket = CaseTicket.create!(account: account, contact: person, case_type: support, title: 'Trámite', origin: :manual)
    at = Time.zone.local(2026, 11, 10, 10)
    CaseTimeEntry.create!(account: account, case_ticket: ticket, user: owner, started_at: at, ended_at: at + minutes.minutes,
                          minutes: minutes, billing: billing)
  end

  before do
    described_class.save_cost!(account, 300)
    account.contracts.create!(contact: contact, contract_type: type, title: 'Iguala mensual', price: 6000, starts_on: Date.new(2026, 1, 1))
    account.contracts.create!(contact: contact, contract_type: type, title: 'Anual', price: 12_000, unit: :year, starts_on: Date.new(2026, 1, 1))
  end

  it 'por cliente: contratos llevados al mes, horas × costo, margen y pérdidas' do
    log(contact, 600)
    log(other, 120)
    report = described_class.new(account.reload, from: '2026-11', to: '2026-11').call
    luna = report[:rows].find { |r| r[:key] == "org-#{organization.id}" }
    expect(luna).to include(contracts: 7000.0, hours: 10.0, cost: 3000.0, margin: 4000.0, loss: false)
    loss = report[:rows].find { |r| r[:key] == "contact-#{other.id}" }
    expect(loss).to include(income: 0.0, cost: 600.0, loss: true, margin_pct: nil)
    expect(report[:rows].first[:key]).to eq("contact-#{other.id}")
    expect(report[:totals]).to include(losses: 1)
  end

  it 'varios meses multiplica los contratos y suma lo cobrable de las horas' do
    profile = account.custom_attributes['kontrolya'].merge('sector' => 'professional_services')
    account.update!(custom_attributes: account.custom_attributes.merge('kontrolya' => profile))
    organization.update!(hourly_rate: 500)
    log(contact, 120, billing: 'billable')
    report = described_class.new(account.reload, from: '2026-10', to: '2026-11').call
    luna = report[:rows].find { |r| r[:key] == "org-#{organization.id}" }
    expect(report[:months]).to eq(2)
    expect(luna).to include(contracts: 14_000.0, billable: 1000.0, income: 15_000.0)
  end
end
