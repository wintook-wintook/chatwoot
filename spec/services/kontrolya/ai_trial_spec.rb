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
      expect(status).to include(source: 'trial', days_left: 16, used_today: 1)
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
      travel_to(17.days.from_now) do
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
    expect(described_class.status(created)).to include(source: 'trial', days_left: 16)
  end

  describe 'IA de cortesía, una sola vez (2026-12-16)' do
    def hook!(key = 'sk-propia')
      create(:integrations_hook, account: account, app_id: 'openai', settings: { 'api_key' => key })
    end

    it 'una cuenta que nunca la usó la tiene disponible y la activa una sola vez' do
      expect(Kontrolya::AiCourtesy.courtesy(account)).to include(state: 'available', offer: true)
      Kontrolya::AiCourtesy.activate!(account)
      account.reload
      expect(account.custom_attributes).to include('ai_trial_source' => 'cliente', 'ai_trial_over_own' => false)
      expect(Kontrolya::AiCourtesy.courtesy(account)).to include(state: 'active', days_left: 16, offer: false)
      expect(described_class.key_for(account)).to eq(platform)
      expect { Kontrolya::AiCourtesy.activate!(account) }.to raise_error(Kontrolya::AiCourtesy::AlreadyUsed)
    end

    it 'la cuenta nueva usa su cortesía al registrarse' do
      described_class.start!(account)
      expect(account.reload.custom_attributes['ai_trial_source']).to eq('registro')
      expect(Kontrolya::AiCourtesy.offer?(account)).to be(false)
    end

    it 'las cuentas que ya tuvieron días (antes de la marca) cuentan como usada' do
      account.update!(custom_attributes: { 'ai_trial_until' => 2.days.ago.iso8601 })
      expect(Kontrolya::AiCourtesy.courtesy(account)).to include(state: 'used', source: 'registro')
      expect { Kontrolya::AiCourtesy.activate!(account) }.to raise_error(Kontrolya::AiCourtesy::AlreadyUsed)
    end

    it 'sin llave de Kontrolya no se ofrece ni se activa' do
      put_platform_key(nil)
      expect(Kontrolya::AiCourtesy.offer?(account)).to be(false)
      expect { Kontrolya::AiCourtesy.activate!(account) }.to raise_error(Kontrolya::AiCourtesy::NoPlatformKey)
    end

    it 'con su llave funcionando no se ofrece' do
      hook!
      expect(Kontrolya::AiCourtesy.courtesy(account)).to include(state: 'own', offer: false)
    end

    it 'con su llave sin saldo se ofrece y, ya activa, va primero la de Kontrolya hasta que guarde otra vez la suya' do
      hook = hook!
      Kontrolya::AiHealth.failed!(account, 'no_credits')
      expect(Kontrolya::AiCourtesy.offer?(account)).to be(true)

      travel_to(1.minute.from_now) { Kontrolya::AiCourtesy.activate!(account) }
      expect(Kontrolya::AiHealth.current(account)).to be_nil
      travel_to(2.minutes.from_now) do
        expect(described_class.key_for(account)).to eq(platform)
        expect(Kontrolya::AiCourtesy.courtesy(account)).to include(state: 'active', over_own: true)

        hook.update!(settings: { 'api_key' => 'sk-recargada' })
        expect(described_class.key_for(account)).to eq('sk-recargada')
      end
    ensure
      Redis::Alfred.delete(Kontrolya::AiHealth.key(account))
    end

    it 'el Súper Administrador permite otra cortesía y al dar días queda como suya' do
      Kontrolya::AiCourtesy.activate!(account)
      described_class.set_until!(account, nil)
      expect(Kontrolya::AiCourtesy.courtesy(account)[:state]).to eq('used')
      Kontrolya::AiCourtesy.allow_again!(account)
      expect(Kontrolya::AiCourtesy.courtesy(account)).to include(state: 'available', offer: true)

      described_class.set_until!(account, 10.days.from_now.to_date)
      expect(account.reload.custom_attributes['ai_trial_source']).to eq('super_admin')
    end

    it 'quitar la fecha a una cuenta que nunca la tuvo no la marca como usada' do
      described_class.set_until!(account, nil)
      expect(Kontrolya::AiCourtesy.used?(account.reload)).to be(false)
    end
  end
end
