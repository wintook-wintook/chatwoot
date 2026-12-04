# frozen_string_literal: true

require 'rails_helper'

# Plan-Organizador-Sectores, Fase 0: capacidades por capas (empresa > sector > General), bandera y dependencias.
RSpec.describe Kontrolya::Capabilities do
  let(:account) { create(:account) }

  def profile(data)
    account.update!(custom_attributes: account.custom_attributes.to_h.merge('kontrolya' => data))
    account.reload
  end

  it 'el catálogo es válido: dependencias y sectores con capacidades que existen, sin ciclos' do
    keys = described_class.keys
    described_class::CATALOG.each do |key, cap|
      expect(Array(cap['depends']) - keys).to be_empty, key
      expect(cap['status']).to be_in(%w[ready planned])
    end
    described_class::SECTORS.each do |key, sector|
      expect(sector['capabilities'].to_h.keys - keys).to be_empty, key
      expect(sector['capabilities'].to_h.values - %w[base optional available]).to be_empty, key
    end
    keys.each { |key| expect(described_class.new(account).on?(key)).to be_in([true, false]) }
  end

  it 'una cuenta de antes queda en General con todo prendido; Proyectos es de base (2026-12-03) salvo que Kontrolya quite su bandera' do
    caps = described_class.new(account)
    expect(caps.sector_key).to eq('general')
    expect(caps.on?(:workshop)).to be(true)
    expect(described_class.general?(:projects)).to be(true)
    expect(Kontrolya::Modules.module_of(:projects)).to be_nil
    account.enable_features!('case_project')
    expect(described_class.new(account.reload).on?(:projects)).to be(true)
    account.disable_features!('case_project')
    expect(described_class.new(account.reload).on?(:projects)).to be(false)
  end

  it 'las generales van en cualquier sector y no se apagan; los sectores solo listan las suyas' do
    general = described_class.keys.select { |key| described_class.general?(key) }
    expect(general).to include('quotes', 'collections', 'contracts', 'appointments', 'events')
    described_class::SECTORS.each_value { |s| expect(s['capabilities'].to_h.keys & general).to be_empty }
    profile('sector' => 'trading', 'capabilities' => { 'quotes' => false, 'collections' => false })
    caps = account.capabilities
    general.each { |key| expect(caps.on?(key)).to be(true), key }
    expect(caps.source(:collections)).to eq('general')
  end

  it 'el sector ya no decide (2026-12-03): sin elección de la empresa va prendida; con módulo apagado, no' do
    profile('sector' => 'trading')
    expect(account.capability?(:workshop)).to be(true) # cuenta de antes: módulos abiertos
    profile('sector' => 'technical_service', 'modules' => {})
    expect(account.capability?(:equipment)).to be(true) # cuenta nueva: módulos prendidos
    Kontrolya::Modules.new(account).set_enabled!(:workshop, false)
    expect(account.reload.capability?(:equipment)).to be(false)
  end

  it 'lo que decide la empresa manda; las dependencias apagadas apagan' do
    profile('sector' => 'technical_service', 'capabilities' => { 'obligations' => true, 'equipment' => false, 'field' => false })
    caps = account.capabilities
    expect(caps.on?(:obligations)).to be(true)
    expect(caps.on?(:equipment)).to be(false)
    expect(caps.on?(:field)).to be(true) # de base desde 2026-12-03: no se apaga
    expect(caps.source(:obligations)).to eq('company')
    expect(account.capability?(:workshop)).to be(false) # necesita Equipos
  end

  it 'el taller solo está activo con la capacidad prendida y su tipo de caso' do
    account.enable_features!('case_work_order')
    Workshop::Setup.new(account, presets: %w[vehicle]).call
    expect(Workshop::Setup.active?(account.reload)).to be(true)
    profile('capabilities' => { 'workshop' => false })
    expect(Workshop::Setup.active?(account)).to be(false)
  end

  it 'Pagos del cliente va siempre con Obligaciones: no sale en la lista ni se prende sola' do
    profile('sector' => 'trading', 'capabilities' => { 'obligations' => false })
    expect(account.capabilities.on?(:client_payments)).to be(false)
    expect(account.capabilities.as_json[:capabilities].pluck(:key)).not_to include('client_payments')
    profile('sector' => 'trading', 'capabilities' => { 'obligations' => true, 'client_tasks' => true })
    caps = described_class.new(account)
    expect([caps.on?(:obligations), caps.on?(:client_payments)]).to eq([true, true])
  end

  it 'las nuevas salen con la etiqueta Beta' do
    rows = described_class.new(account).as_json[:capabilities].index_by { |row| row[:key] }
    expect(%w[workshop workshop_internal route_sales travel_expenses obligations].map { |key| rows[key][:beta] }).to all(be(true))
    expect(rows['quotes'][:beta]).to be(false)
  end

  it 'una cuenta nueva trae todos los módulos prendidos y ya no elige sector' do
    fresh = Account.create!(name: 'Recién creada')
    caps = described_class.new(fresh)
    expect(caps.sector_pending?).to be(false)
    expect(caps.on?(:workshop)).to be(true)
    expect(Kontrolya::Modules.new(fresh).reviewed?).to be(false)
  end

  it 'la migración guarda como elección de la empresa lo que su sector prendía (nada cambia)' do
    profile('sector' => 'technical_service')
    before = described_class.new(account, ignore_modules: true, by_sector: true)
    expect([before.on?(:equipment), before.on?(:obligations)]).to eq([true, false])
    chosen = described_class.switchable_keys.index_with { |key| before.send(:chosen?, key) }
    profile('sector' => 'technical_service', 'capabilities' => chosen)
    expect([account.capability?(:equipment), account.capability?(:obligations)]).to eq([true, false])
  end

  it 'las cuentas de antes (sin nada guardado) siguen en General, con todo' do
    account.update_columns(custom_attributes: {}) # rubocop:disable Rails/SkipsModelValidations
    expect(described_class.new(account.reload).sector_key).to eq('general')
  end
end
