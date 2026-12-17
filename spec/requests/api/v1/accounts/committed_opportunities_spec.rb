# frozen_string_literal: true

require 'rails_helper'

# 2026-12-17: comprometida = abierta (en curso o pospuesta) con la marca del cliente. Cada cifra de «Dinero en juego»
# debe dar lo mismo que la lista que abre.
RSpec.describe 'Oportunidades comprometidas' do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:team) { create(:team, account: account) }
  let(:type) { account.case_types.create!(name: 'Venta Big', case_class: :commercial) }
  let(:headers) { admin.create_new_auth_token }
  let(:list_url) { "/api/v1/accounts/#{account.id}/case_tickets" }

  def deal(amount, attrs = {})
    CaseTicket.create!({ account: account, contact: create(:contact, account: account), case_type: type, title: "Trato #{amount}",
                         origin: :manual, amount: amount, currency: 'MXN', committed_at: 1.day.ago,
                         expected_close_at: Date.current + 60 }.merge(attrs))
  end

  def listed(params = {})
    get list_url, params: { case_class: 'commercial', committed: true, internal_use: 'exclude' }.merge(params), headers: headers
    response.parsed_body['case_tickets'].sum { |t| t['amount'].to_f }
  end

  def committed_amounts(params = {})
    get "/api/v2/accounts/#{account.id}/case_reports/pipeline", params: params, headers: headers
    total = response.parsed_body['summary']['commitments']['total'].to_h { |r| [r['currency'], r['amount']] }
    by_type = response.parsed_body['committed_by_type'].to_h { |r| [r['currency'], r['committed_amount']] }
    [total, by_type]
  end

  before do
    deal(100)
    deal(200, expected_close_at: Date.current - 3, team: team)
    deal(400, currency: 'USD')
    deal(800).postpone!(until_date: Date.current + 10)
    deal(1600, committed_at: nil)
    deal(3200).update!(status: :closed, outcome: :won, outcome_at: Time.current)
    deal(6400).update!(status: :closed, outcome: :lost, outcome_at: Time.current)
    deal(12_800, organization: account.organizations.create!(name: 'Mi empresa', internal_use: true))
  end

  it 'la lista da lo mismo que el Dashboard, sin ganadas ni perdidas y con las pospuestas' do
    expect(committed_amounts).to eq([{ 'MXN' => 1100.0, 'USD' => 400.0 }] * 2)
    expect(listed(currency: 'MXN')).to eq(1100.0)
    expect(listed(currency: 'USD', case_type_id: type.id)).to eq(400.0)
  end

  it 'por equipo también cuadra' do
    expect(committed_amounts(team_id: team.id).first).to eq('MXN' => 200.0)
    expect(listed(team_id: team.id)).to eq(200.0)
  end

  it 'Dali cuenta todas las vencidas (no solo las que enlista) y sin Uso interno' do
    9.times { |i| deal(i + 1, expected_close_at: Date.current - 1) }
    grant = Access::Grant.for(account.account_users.find_by(user: admin))
    health = Sales::Insights.new(account: account, user: admin, grant: grant).pipeline_health
    expect(health[:committed_overdue_count]).to eq(10)
    expect(health[:committed_overdue].size).to eq(Sales::Insights::LIMIT)
  end
end
