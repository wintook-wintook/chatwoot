# frozen_string_literal: true

require 'rails_helper'

# Plan-Organizador-Sectores F1.2 Lo incluido: horas, casos o visitas del periodo que se descuentan solas, avisos al
# 80 % y al 100 %, el aviso en el caso y la herramienta del agente.
RSpec.describe Contracts::Included do
  let(:account) { create(:account) }
  let(:owner) { create(:user, account: account, role: :administrator) }
  let(:contact) { create(:contact, account: account, name: 'Lucía Pérez') }
  let(:support) { CaseType.create!(account: account, name: 'Soporte', color: '#3b82f6', case_class: :support) }
  let(:type) { account.contract_types.create!(name: 'Póliza', automation: { included: { kind: 'hours', amount: 10, period: 'month' } }) }
  let(:contract) do
    account.contracts.create!(contact: contact, contract_type: type, title: 'Soporte mensual', price: 3000,
                              starts_on: Date.new(2026, 1, 1), assignee: owner)
  end
  let(:today) { Date.new(2026, 11, 20) }

  def ticket = @ticket ||= CaseTicket.create!(account: account, contact: contact, case_type: support, title: 'No imprime', origin: :manual)

  def log(minutes, at: Time.zone.local(2026, 11, 10, 10), billing: nil)
    CaseTimeEntry.create!(account: account, case_ticket: ticket, user: owner, started_at: at, ended_at: at + minutes.minutes,
                          minutes: minutes, billing: billing)
  end

  it 'toma lo del tipo y descuenta las horas del mes (lo cobrable o interno no cuenta)' do
    expect(contract.included_plan).to eq('kind' => 'hours', 'amount' => 10.0, 'period' => 'month')
    log(240)
    log(180, billing: 'billable')
    log(60, at: Time.zone.local(2026, 10, 30, 10))
    usage = described_class.new(contract, today).usage
    expect(usage).to include(used: 4.0, left: 6.0, percent: 40)
    expect(usage[:text]).to eq('Le quedan 6 de 10 h de su póliza')
  end

  it 'cuenta casos del periodo anual desde el aniversario' do
    contract.update!(included: { kind: 'cases', amount: 2, period: 'year' })
    ticket
    usage = described_class.new(contract.reload, today).usage
    expect([usage[:from], usage[:to], usage[:used]]).to eq([Date.new(2026, 1, 1), Date.new(2026, 12, 31), 1.0])
  end

  it 'avisa al 80 % y al 100 % una sola vez por periodo' do
    contract # con Horas cobrables, el tiempo se marca «póliza» si ya tiene contrato con horas
    log(510)
    expect(described_class.new(contract, today).alert!).to eq(80)
    expect(described_class.new(contract.reload, today).alert!).to be_nil
    log(120)
    expect(described_class.new(contract.reload, today).alert!).to eq(100)
    expect(CaseTask.where(contact_id: contact.id).pluck(:title)).to include(a_string_including('Póliza agotada'))
  end

  it 'el caso del cliente trae su saldo (de base desde 2026-12-03: no se apaga)' do
    contract
    log(120)
    rows = described_class.for_customer(account, contact.id, nil)
    expect(rows.sole).to include(title: 'Soporte mensual', contract_id: contract.id)
    account.update!(custom_attributes: { 'kontrolya' => { 'capabilities' => { 'included' => false } } })
    expect(described_class.for_customer(account.reload, contact.id, nil).size).to eq(1)
  end
end
