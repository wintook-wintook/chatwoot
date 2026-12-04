# frozen_string_literal: true

require 'rails_helper'

# Plan-Organizador-Sectores F1.1/F1.2 — el tipo guarda avisos y lo incluido; la lista trae «vence este mes», el saldo
# y lo hecho para renovar; el caso trae el saldo de la póliza del cliente; el agente de clientes tiene saldo_poliza.
RSpec.describe 'Contracts renewals and included API' do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:contact) { create(:contact, account: account, name: 'Ana') }
  let(:base) { "/api/v1/accounts/#{account.id}" }
  let(:headers) { admin.create_new_auth_token }

  it 'el tipo guarda días de aviso y lo incluido; la lista trae saldo y «vence este mes»' do
    post "#{base}/contract_types", params: { contract_type: { name: 'Póliza', default_term_months: 12,
                                                              automation: { renewal_days: [45, 10], renewal_notify: false,
                                                                            included: { kind: 'visits', amount: 2 } } } },
                                   headers: headers, as: :json
    type = response.parsed_body['contract_type']
    expect(type['automation']).to include('renewal_days' => [45, 10], 'notice_days' => 45, 'renewal_notify' => false,
                                          'included' => { 'kind' => 'visits', 'amount' => 2.0, 'period' => 'month' })

    contract = account.contracts.create!(contact: contact, contract_type_id: type['id'], title: 'Póliza anual', price: 100,
                                         starts_on: Date.current.end_of_month.advance(years: -1), term_months: 12)
    get "#{base}/contracts", params: { ending: 'this_month' }, headers: headers
    body = response.parsed_body
    expect(body['meta']['ending_this_month']).to include('count' => 1, 'amount' => 100.0)
    row = body['contracts'].sole
    expect(row['included_usage']).to include('kind' => 'visits', 'amount' => 2.0, 'used' => 0.0)
    expect(row['own_included']).to be_nil
    expect(row['notice_days']).to eq(45)

    patch "#{base}/contracts/#{contract.id}", params: { contract: { included: { kind: 'hours', amount: 5, period: 'year' } } },
                                              headers: headers, as: :json
    expect(response.parsed_body['contract']['own_included']).to eq('kind' => 'hours', 'amount' => 5.0, 'period' => 'year')
  end

  it 'el detalle del caso trae el saldo de la póliza y el agente de clientes tiene saldo_poliza' do
    type = account.contract_types.create!(name: 'Soporte', automation: { included: { kind: 'cases', amount: 3 } })
    account.contracts.create!(contact: contact, contract_type: type, title: 'Soporte mensual', price: 10, starts_on: Date.current)
    support = CaseType.create!(account: account, name: 'Soporte', color: '#3b82f6', case_class: :support)
    ticket = CaseTicket.create!(account: account, contact: contact, case_type: support, title: 'Falla', origin: :manual)
    get "#{base}/case_tickets/#{ticket.id}", headers: headers
    balance = response.parsed_body['case_ticket']['policy_balances'].sole
    expect(balance['text']).to eq('Le quedan 2 de 3 casos de su póliza')

    inbox = create(:inbox, account: account)
    agent = Motor2::Functions::Form.new(account, { kind: 'customers', name: 'Clientes', enabled: true, inbox_ids: [inbox.id],
                                                   settings: { 'areas' => { 'support' => { 'on' => true } } } }, user: admin).save
    conversation = create(:conversation, account: account, inbox: inbox, contact: contact)
    runner = Motor2::Runner.new(Motor2::Config.new(agent.reload), state: Motor2::State.new, conversation: conversation)
    skill = Motor2::Skills.for(runner).find { |s| s.key == 'policy_balance' }
    expect(skill.call('saldo_poliza', {})[:polizas].sole[:saldo]).to eq('Le quedan 2 de 3 casos de su póliza')
  end
end
