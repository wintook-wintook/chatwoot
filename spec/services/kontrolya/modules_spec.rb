# frozen_string_literal: true

require 'rails_helper'

# Módulos de Kontrolya: paquetes comerciales de capacidades (config/kontrolya/modules.yml).
RSpec.describe Kontrolya::Modules do
  let(:account) { create(:account) }

  def profile(data)
    account.update!(custom_attributes: account.custom_attributes.to_h.merge('kontrolya' => data))
    account.reload
  end

  def on?(key) = Kontrolya::Capabilities.new(account.reload).on?(key)

  # La prueba, el código y los vencimientos solo existen con el cobro de licencias prendido.
  def with_licensing = allow(described_class).to receive(:licensing?).and_return(true)

  it 'el catálogo es válido: cada capacidad existe, no es general y está en un solo módulo' do
    caps = Kontrolya::Capabilities::CATALOG
    all = described_class::CATALOG.values.flat_map { |mod| mod['capabilities'] }
    expect(all - caps.keys).to be_empty
    expect(all.select { |key| Kontrolya::Capabilities.general?(key) }).to be_empty
    expect(all.uniq.size).to eq(all.size)
  end

  it 'una cuenta de antes (sin módulos guardados) los tiene todos; la migración deja solo los que usaba' do
    profile('sector' => 'trading', 'capabilities' => { 'route_sales' => true })
    expect(described_class.new(account).state(:workshop)).to eq('active')
    described_class.new(account).grandfather!
    modules = described_class.new(account.reload)
    expect([modules.enabled?(:route_sales), modules.enabled?(:workshop)]).to eq([true, false])
    expect([on?(:route_sales), on?(:workshop)]).to eq([true, false])
  end

  it 'con cobro de licencias, sin licencia no prende; la prueba la prende, se usa una vez y vence sola' do
    with_licensing
    profile('sector' => 'general', 'modules' => {})
    expect(on?(:workshop)).to be(false)
    modules = described_class.new(account)
    modules.start_trial!(:workshop, nil)
    expect(on?(:workshop)).to be(true)
    expect(described_class.new(account.reload).state(:workshop)).to eq('trial')
    expect { described_class.new(account).start_trial!(:workshop, nil) }.to raise_error(ArgumentError)

    travel_to 31.days.from_now do
      expect(described_class.new(account.reload).state(:workshop)).to eq('expired')
      expect(on?(:workshop)).to be(false)
    end
  end

  it 'Kontrolya lo activa (sin vencimiento) o lo apaga sin borrar nada' do
    with_licensing
    profile('sector' => 'general', 'modules' => {})
    described_class.new(account).set!(:accounting_office, 'active')
    expect(on?(:obligations)).to be(true)
    described_class.new(account.reload).set!(:accounting_office, 'off')
    expect(on?(:obligations)).to be(false)
  end

  it 'con licencia el administrador lo apaga y lo prende; sin licencia no' do
    with_licensing
    profile('sector' => 'general', 'modules' => {})
    expect { described_class.new(account).set_enabled!(:workshop, true) }.to raise_error(ArgumentError)
    described_class.new(account).start_trial!(:workshop, nil)
    described_class.new(account.reload).set_enabled!(:workshop, false)
    expect(on?(:workshop)).to be(false)
    expect(described_class.new(account.reload).state(:workshop)).to eq('trial')
    described_class.new(account.reload).set_enabled!(:workshop, true)
    expect(on?(:workshop)).to be(true)
  end

  it 'el código de Kontrolya da la licencia una sola vez, solo en su cuenta, y con fecha vence' do
    with_licensing
    profile('sector' => 'general', 'modules' => {})
    code = described_class.new(account).generate_code!(:route_sales, until_date: Date.current + 365)
    other = create(:account)
    other.update!(custom_attributes: { 'kontrolya' => { 'sector' => 'general', 'modules' => {} } })
    expect { described_class.new(other).redeem!(code, nil) }.to raise_error(ArgumentError)

    expect(described_class.new(account.reload).redeem!(code.downcase, nil)).to eq('route_sales')
    expect(on?(:route_sales)).to be(true)
    expect { described_class.new(account.reload).redeem!(code, nil) }.to raise_error(ArgumentError)
    travel_to 366.days.from_now do
      expect(described_class.new(account.reload).state(:route_sales)).to eq('expired')
      expect(on?(:route_sales)).to be(false)
    end
  end

  it 'Taller de uso interno va con el módulo Taller: prendido con él, apagado con él' do
    profile('sector' => 'general', 'modules' => {})
    expect(on?(:workshop_internal)).to be(true)
    described_class.new(account).set_enabled!(:workshop, false)
    expect(on?(:workshop_internal)).to be(false)
  end

  it 'sin cobro de licencias (hoy): todos con licencia y prendidos; el Administrador los apaga o los prende' do
    profile('sector' => 'general', 'modules' => {})
    modules = described_class.new(account)
    expect([modules.state(:workshop), modules.enabled?(:workshop), on?(:workshop)]).to eq(['active', true, true])
    expect(modules.as_json.find { |m| m[:key] == 'workshop' }[:can_trial]).to be(false)
    modules.set_enabled!(:workshop, false)
    expect(on?(:workshop)).to be(false)
    expect(described_class.new(account.reload).reviewed?).to be(true)
    expect { described_class.new(account.reload).start_trial!(:workshop, nil) }.to raise_error(ArgumentError)
  end

  it 'una cuenta nueva (AccountBuilder) nace con los módulos apagados; prender uno lo abre y cuenta como revisado' do
    _user, fresh = AccountBuilder.new(account_name: 'Nueva', email: "nueva#{SecureRandom.hex(4)}@example.com",
                                      user_full_name: 'Dueña', user_password: 'Password1!').perform
    modules = described_class.new(fresh.reload)
    expect(described_class.keys.map { |key| modules.open?(key) }).to all(be(false))
    expect(modules.reviewed?).to be(false)
    expect(Kontrolya::Capabilities.new(fresh).on?(:workshop)).to be(false)

    modules.set_enabled!(:workshop, true)
    modules = described_class.new(fresh.reload)
    expect([modules.open?(:workshop), modules.open?(:route_sales), modules.reviewed?]).to eq([true, false, true])
  end

  # Módulo «Agentes de IA» (2026-12-15): las cuentas de antes lo conservan; las nuevas nacen sin él.
  describe 'Agentes de IA' do
    it 'una cuenta de antes lo tiene y, al acomodar sus módulos, lo conserva aunque su sector no lo traiga' do
      profile('sector' => 'trading', 'capabilities' => { 'route_sales' => true })
      expect(on?(:ai_agents)).to be(true)
      described_class.new(account).grandfather!
      expect(described_class.new(account.reload).enabled?(:ai_agents)).to be(true)
      expect(on?(:ai_agents)).to be(true)
    end

    it 'una cuenta que ya acomodó sus módulos antes de que existiera lo tiene prendido' do
      profile('sector' => 'general', 'modules' => { 'workshop' => { 'status' => 'active', 'enabled' => false } })
      expect(on?(:ai_agents)).to be(true)
    end

    it 'una cuenta nueva nace sin él; el Administrador lo prende' do
      _user, fresh = AccountBuilder.new(account_name: 'Nueva IA', email: "ia#{SecureRandom.hex(4)}@example.com",
                                        user_full_name: 'Dueña', user_password: 'Password1!').perform
      expect(Kontrolya::Capabilities.new(fresh.reload).on?(:ai_agents)).to be(false)
      described_class.new(fresh).set_enabled!(:ai_agents, true)
      expect(Kontrolya::Capabilities.new(fresh.reload).on?(:ai_agents)).to be(true)
    end

    it 'la cuenta dice de qué módulo es cada capacidad (para el aviso a quien no es Administrador)' do
      expect(described_class.names_by_capability['ai_agents']).to eq('Agentes de IA')
    end
  end
end
