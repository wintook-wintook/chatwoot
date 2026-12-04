# frozen_string_literal: true

require 'rails_helper'

# Plan-Servicio-Taller-Equipos T6 — mantenimiento cada N horas: estima el uso por el promedio de las lecturas y
# genera la orden cuando llega (lo que llegue primero, fecha o uso); la lectura también llega por el portal.
RSpec.describe MaintenancePlans::Usage do
  let(:account) { create(:account) }
  let(:contact) { create(:contact, account: account) }
  let(:type) { Workshop::Setup.new(account, presets: %w[machinery]).call[:case_type] }
  let(:machinery) { EquipmentType.find_by(account_id: account.id, preset: 'machinery') }
  let(:asset) { account.customer_assets.create!(contact: contact, name: 'Montacargas', identifier: 'ECO-12', equipment_type: machinery) }

  def read(value, days_ago)
    EquipmentReading.create!(account: account, customer_asset: asset, value: value, read_at: days_ago.days.ago, source: 'manual')
  end

  def plan(attrs = {})
    MaintenancePlan.create!({ account: account, contact: contact, customer_asset: asset, case_type: type, title: 'Servicio 250 h',
                              every: 6, unit: :month, next_due_on: 5.months.from_now.to_date, every_usage: 250 }.merge(attrs))
  end

  before do
    account.enable_features!('case_work_order')
    type # crea la plantilla de Montacargas antes del equipo
    read(1000, 60)
    read(1200, 10)
  end

  it 'estima por el promedio diario y toca con 5 % de anticipación' do
    usage = described_class.new(plan(next_due_usage: 1250))
    expect(usage.daily_rate).to eq(4)
    expect(usage.estimate).to eq(1240.0)
    expect(usage).to be_due
    expect(described_class.new(plan(next_due_usage: 1300)).due_on).to eq(Date.current + 15)
  end

  it 'el plan nuevo arranca desde la última lectura; el job genera la orden por uso y corre el siguiente servicio' do
    expect(plan.next_due_usage).to eq(1450)
    due = plan(next_due_usage: 1250)
    MaintenancePlans::GenerateJob.perform_now
    expect(due.case_tickets.count).to eq(1)
    expect(due.reload.next_due_usage).to eq(1490)
    expect(due.next_due_on).to be > Date.current
  end

  it 'sin medidor en el tipo no deja programar por uso' do
    asset.update!(equipment_type: nil)
    expect { plan }.to raise_error(ActiveRecord::RecordInvalid, /medidor/)
  end
end
