# frozen_string_literal: true

require 'rails_helper'

# Plan-Organizador-Sectores F1.1 Renovaciones: avisos por días del tipo, oportunidad con su cotización, tarea al
# responsable, se le manda al cliente, sin repetir, y al ganar la cotización se renueva el contrato.
RSpec.describe Contracts::Renewals do
  let(:account) { create(:account) }
  let(:owner) { create(:user, account: account, role: :administrator, name: 'Ana Ventas') }
  let(:contact) { create(:contact, account: account, name: 'Mario Duarte') }
  let(:inbox) { create(:inbox, account: account) }
  let(:item) { account.catalog_items.create!(name: 'Póliza de soporte', kind: :service, price: 1200, active: true) }
  let(:type) { account.contract_types.create!(name: 'Póliza', default_term_months: 12) }
  let(:today) { Date.new(2026, 11, 29) }
  let(:contract) do
    account.contracts.create!(contact: contact, contract_type: type, catalog_item: item, price_from_catalog: true,
                              quantity: 2, starts_on: Date.new(2025, 12, 20), term_months: 12, assignee: owner)
  end

  before do
    CaseType.create!(account: account, name: 'Venta', color: '#8b5cf6', case_class: :commercial)
    create(:conversation, account: account, inbox: inbox, contact: contact)
  end

  it 'al primer aviso arma la oportunidad con su cotización, se la manda y deja la tarea' do
    expect(described_class.new(contract, today).due_days).to eq([60, 30])

    data = described_class.new(contract, today).call
    quote = Quote.find(data['quote_id'])
    expect(quote.items.sole).to have_attributes(catalog_item_id: item.id, quantity: 2, unit_price: 1200)
    expect(quote.opportunity.title).to eq('Renovación: Póliza de soporte')
    expect(data).to include('notified' => [60, 30], 'sent' => true)
    task = CaseTask.find(data['task_id'])
    expect(task).to have_attributes(assignee_id: owner.id, case_ticket_id: quote.opportunity_id)
    expect(task.title).to include('vence en 21 días')
  end

  it 'no repite los avisos ni la cotización; el siguiente aviso solo agrega su tarea' do
    described_class.new(contract, today).call
    expect(described_class.new(contract.reload, today).call).to be_nil
    expect(Quote.where(contact: contact).count).to eq(1)

    data = described_class.new(contract.reload, Date.new(2026, 12, 14)).call
    expect(data['notified']).to eq([60, 30, 7])
    expect(Quote.where(contact: contact).count).to eq(1)
  end

  it 'los días y lo que hace salen del tipo; «por renovar» usa el mayor aviso' do
    type.update!(automation: { renewal_days: [15], renewal_opportunity: false, renewal_task: true })
    contract.update!(next_charge_on: Date.new(2027, 1, 1))
    expect(contract.state(today)).to eq('active')
    expect(account.contracts.in_state('renewal_due', today)).to be_empty
    expect(contract.state(Date.new(2026, 12, 6))).to eq('renewal_due')
    expect(account.contracts.in_state('renewal_due', Date.new(2026, 12, 6))).to eq([contract])

    expect(described_class.new(contract, today).call).to be_nil
    data = described_class.new(contract, Date.new(2026, 12, 6)).call
    expect(data).not_to have_key('quote_id')
    expect(CaseTask.find(data['task_id']).case_ticket_id).to be_nil
  end

  it 'ganar la cotización de renovación renueva el contrato' do
    data = described_class.new(contract, today).call
    quote = Quote.find(data['quote_id'])
    Quotes::StatusService.new(quote, actor: owner).apply!('won', accepted_by_name: 'Mario')
    expect(contract.reload.ends_on).to eq(Date.new(2027, 12, 20))
    expect(contract.renewal['renewed_at']).to be_present
  end

  it 'el job diario solo avisa con la capacidad prendida' do
    contract
    catalog = Kontrolya::Capabilities::CATALOG
    capability_off(:renewals)
    Contracts::DailyJob.perform_now(today)
    expect(contract.reload.renewal).to eq({})

    stub_const('Kontrolya::Capabilities::CATALOG', catalog)
    Contracts::DailyJob.perform_now(today)
    expect(contract.reload.renewal['notified']).to eq([60, 30])
  end
end
