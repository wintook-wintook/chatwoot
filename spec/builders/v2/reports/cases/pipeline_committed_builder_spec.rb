# frozen_string_literal: true

require 'rails_helper'

# 2026-12-17 — pestaña «Comprometidas»: cuatro cortes por la fecha prometida, sin encimarse y con sus totales.
RSpec.describe V2::Reports::Cases::PipelineCommittedBuilder do
  let(:account) { create(:account) }
  let(:contact) { create(:contact, account: account, name: 'Ferretería Sol') }
  let(:venta)   { account.case_types.create!(name: 'Venta ZZ', case_class: :commercial) }
  let(:today)   { Date.new(2026, 12, 16) } # miércoles

  def deal(amount, close, attrs = {})
    CaseTicket.create!({ account: account, title: "Trato #{amount}", contact: contact, case_type: venta, origin: :manual, amount: amount,
                         currency: 'MXN', committed_at: 1.day.ago, expected_close_at: close }.merge(attrs))
  end

  def build(params = {}) = described_class.new(account: account, params: params).build

  def buckets(report) = report[:buckets].to_h { |b| [b[:key], b[:items].pluck(:amount)] }

  before { travel_to(today.in_time_zone + 12.hours) }

  it 'reparte por la fecha prometida; cada corte suma lo suyo y entre todos dan el total' do
    deal(10, today - 1)
    deal(20, today)
    deal(40, Date.new(2026, 12, 20)) # domingo: todavía esta semana
    deal(80, Date.new(2026, 12, 21))
    deal(160, Date.new(2026, 12, 31))
    deal(320, Date.new(2027, 1, 1))
    deal(640, today, committed_at: nil)
    deal(1280, today).update!(status: :closed, outcome: :won, outcome_at: Time.current)

    report = build
    expect(buckets(report)).to eq('overdue' => [10.0], 'this_week' => [20.0, 40.0], 'rest_of_month' => [80.0, 160.0], 'later' => [320.0])
    expect(report[:total]).to match([a_hash_including(currency: 'MXN', amount: 630.0, count: 6)])
    expect(report[:buckets].sum { |b| b[:values].sum { |v| v[:amount] } }).to eq(630.0)
    expect(report[:by_type].sole).to include(committed_amount: 630.0, overdue: 10.0, this_week: 60.0, rest_of_month: 240.0, later: 320.0)
  end

  context 'when es la última semana del mes' do
    let(:today) { Date.new(2026, 12, 30) }

    it '«Resto del mes» queda vacío, no con fechas al revés' do
      deal(5, Date.new(2027, 1, 2)) # sábado de esa misma semana
      deal(7, Date.new(2027, 1, 4))
      expect(buckets(build)).to eq('overdue' => [], 'this_week' => [5.0], 'rest_of_month' => [], 'later' => [7.0])
    end
  end

  it 'cada oportunidad dice su cliente, los días tarde, la nota y cuántas veces movió la fecha' do
    late = deal(10, today - 5, commit_note: 'Deposita el viernes')
    changes = late.assign_commercial_data(expected_close_at: today - 3)
    late.save!
    late.log_commercial_change!(changes)
    expect(build[:buckets].first[:items].sole).to include(client: 'Ferretería Sol', days_late: 3, note: 'Deposita el viernes', moved: 1)
  end

  it 'con tope por corte, el conteo y el total siguen siendo los de todas; y filtra por moneda' do
    stub_const("#{described_class}::LIMIT", 2)
    3.times { deal(100, today) }
    deal(50, today, currency: 'USD')
    week = build(currency: 'MXN')[:buckets].second
    expect(week).to include(count: 3)
    expect(week[:items].size).to eq(2)
    expect(week[:values].sole).to include(amount: 300.0, currency: 'MXN')
  end
end
