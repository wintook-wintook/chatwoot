require 'rails_helper'

# Dali incluido al registrarse (2026-12-07): la llave de Kontrolya los primeros días, con tope diario.
RSpec.describe Kontrolya::AiTrial do
  let(:account) { create(:account) }
  let(:platform) { 'sk-kontrolya-test' }

  def put_platform_key(value)
    InstallationConfig.where(name: described_class::KEY).first_or_create(value: '', locked: false)
                      .update!(value: value && described_class.encrypt(value))
    GlobalConfig.clear_cache
  end

  def put_config(name, value)
    InstallationConfig.where(name: name).first_or_create(value: value, locked: false).update!(value: value)
    GlobalConfig.clear_cache
  end

  before do
    put_platform_key(platform)
    Redis::Alfred.delete(described_class.counter_key(account))
  end

  after do
    InstallationConfig.where(name: [described_class::KEY, described_class::DAYS, described_class::LIMIT]).delete_all
    GlobalConfig.clear_cache
  end

  it 'guarda la llave cifrada y la lee de vuelta' do
    raw = InstallationConfig.find_by(name: described_class::KEY).value
    expect(raw).to start_with('enc:')
    expect(raw).not_to include(platform)
    expect(described_class.platform_key).to eq(platform)
  end

  it 'una cuenta de antes (sin días) no usa la llave de Kontrolya' do
    expect(described_class.key_for(account)).to be_nil
    expect(described_class.available?(account)).to be(false)
    expect(described_class.status(account)[:source]).to eq('none')
  end

  context 'with sus días incluidos' do
    before { described_class.start!(account) }

    it 'usa la de Kontrolya, cuenta el uso y dice cuántos días le quedan' do
      expect(described_class.key_for(account)).to eq(platform)
      status = described_class.status(account)
      expect(status).to include(source: 'trial', days_left: 15, used_today: 1)
    end

    it 'los embeddings no cuentan para el tope' do
      described_class.key_for(account, count: false)
      expect(described_class.used_today(account)).to eq(0)
    end

    it 'al llegar al tope del día se pausa' do
      put_config(described_class::LIMIT, '2')
      2.times { described_class.key_for(account) }
      expect(described_class.key_for(account)).to be_nil
      expect(described_class.available?(account)).to be(false)
      expect(described_class.status(account)[:paused]).to be(true)
    end

    it 'cuando conecta la suya, usa siempre la suya (y no cuenta)' do
      create(:integrations_hook, account: account, app_id: 'openai', settings: { 'api_key' => 'sk-propia' })
      expect(described_class.key_for(account)).to eq('sk-propia')
      expect(described_class.used_today(account)).to eq(0)
      expect(described_class.status(account)[:source]).to eq('own')
    end

    it 'pasados los días ya no la usa' do
      travel_to(16.days.from_now) do
        expect(described_class.key_for(account)).to be_nil
        expect(described_class.status(account)[:source]).to eq('ended')
      end
    end

    it 'el Súper Administrador le da más días o se los quita' do
      described_class.set_until!(account, 30.days.from_now.to_date)
      travel_to(20.days.from_now) { expect(described_class.key_for(account)).to eq(platform) }
      described_class.set_until!(account, nil)
      expect(described_class.key_for(account)).to be_nil
    end
  end

  it 'sin llave puesta, la cuenta nueva no recibe días (no le corren sin poder usarlos)' do
    put_platform_key(nil)
    described_class.start!(account)
    expect(account.reload.custom_attributes).not_to have_key(described_class::UNTIL_ATTR)
  end

  it 'al registrarse (AccountBuilder) la cuenta recibe sus días' do
    _user, created = AccountBuilder.new(account_name: 'Nueva', email: "nueva#{SecureRandom.hex(3)}@example.com",
                                        user_full_name: 'Nueva', user_password: 'Password1!', confirmed: true).perform
    expect(described_class.status(created)).to include(source: 'trial', days_left: 15)
  end
end
