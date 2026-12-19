require 'rails_helper'

RSpec.describe Crmzeus::CustomerSync do
  let(:account) { create(:account) }
  let(:created) { { 'error' => false, 'CLIENTE_ID' => 373_461, 'CLAVE' => 'WT199261', 'CLAVE_CLIENTE_ID' => 373_462, 'DIR_CLI_ID' => 373_463 } }
  let(:organization) { Organization.create!(account: account, name: 'Wintook Prueba 199261', stage: :customer) }
  let(:client) { instance_double(Crmzeus::Client, catalog: []) }
  let(:sync) { described_class.new(organization, client: client) }
  let(:country) { CrmCountry.create!(account: account, name: 'México') }
  let(:city) { CrmCity.create!(account: account, state: CrmState.create!(account: account, country: country, name: 'Colima'), name: 'Colima') }
  let!(:address) do
    organization.addresses.create!(account: account, consignee_name: 'Principal', is_primary: true, street: 'Av. Juárez', city: city)
  end

  before do
    allow(client).to receive(:catalog).with('getLst_Pais', {}).and_return([{ 'PAIS_ID' => 1, 'NOMBRE' => 'MEXICO' }])
    allow(client).to receive(:catalog).with('getLst_Estado', { PAIS_ID: 1 }).and_return([{ 'ESTADO_ID' => 6, 'NOMBRE' => 'COLIMA' }])
    allow(client).to receive(:catalog).with('getLst_Ciudad', { ESTADO_ID: 6 }).and_return([{ 'CIUDAD_ID' => 60, 'NOMBRE' => 'Colima' }])
  end

  it 'da de alta y guarda la liga y la clave final que regresa CRMZeus' do
    allow(client).to receive(:upsert_organization).and_return(created)

    expect(sync.push!).to eq([])
    expect(client).to have_received(:upsert_organization)
      .with(hash_including('TIPO_ORG' => 1, 'NOMBRE_COMERCIAL' => 'Wintook Prueba 199261', 'NOMBRE_CALLE' => 'Av. Juárez', 'CIUDAD_ID' => 60))
    expect(organization.reload).to have_attributes(crmzeus_id: 373_461, crmzeus_key_id: 373_462, crmzeus_address_id: 373_463,
                                                   key: 'WT199261', crmzeus_error: nil)
    expect(organization.crmzeus_synced_at).to be_present
  end

  it 'quita los espacios de las claves numéricas de Microsip' do
    allow(client).to receive(:upsert_organization).and_return(created.merge('CLAVE' => '       813'))

    sync.push!

    expect(organization.reload.key).to eq('813')
  end

  it 'si la clave ya la usa otra organización de Wintook, deja la liga y una nota' do
    Organization.create!(account: account, name: 'Otra', key: 'WT199261')
    allow(client).to receive(:upsert_organization).and_return(created)

    expect(sync.push!.first).to include('WT199261')
    expect(organization.reload).to have_attributes(crmzeus_id: 373_461, key: nil)
  end

  it 'ligado: manda sus ids para actualizar' do
    organization.update!(crmzeus_id: 373_461, crmzeus_key_id: 373_462, crmzeus_address_id: 373_463)
    allow(client).to receive(:upsert_organization).and_return(created)

    sync.push!

    expect(client).to have_received(:upsert_organization)
      .with(hash_including('CLIENTE_ID' => 373_461, 'CLAVE_CLIENTE_ID' => 373_462, 'DIR_CLI_ID' => 373_463))
  end

  it 'si CRMZeus rechaza, levanta su mensaje y no liga' do
    allow(client).to receive(:upsert_organization).and_raise(Crmzeus::Client::Error, 'misma Clave')

    expect { sync.push! }.to raise_error(Crmzeus::Client::Error, 'misma Clave')
    expect(organization.reload.crmzeus_id).to be_nil
  end

  describe 'alta sin calle o sin ciudad' do
    before { allow(client).to receive(:upsert_organization) }

    def missing_message(*keys)
      missing = keys.map { |key| I18n.t("organizations.errors.#{key}") }.join(I18n.t('organizations.errors.crmzeus_and'))
      I18n.t('organizations.errors.crmzeus_address', missing: missing)
    end

    it 'sin domicilio no la manda y dice qué falta' do
      address.delete # el principal no se borra por la app; un prospecto viejo puede no tenerlo
      expect { described_class.new(organization.reload, client: client).push! }
        .to raise_error(described_class::MissingAddress, missing_message('crmzeus_missing_street', 'crmzeus_missing_city'))
      expect(client).not_to have_received(:upsert_organization)
    end

    it 'en español dice «y», no «and»' do
      address.delete
      message = 'Para darlo de alta como cliente en Kontrolya CRM Administrativo falta en la pestaña Domicilio: la calle y la ciudad'
      I18n.with_locale(:es) do
        expect { described_class.new(organization.reload, client: client).push! }.to raise_error(described_class::MissingAddress, message)
      end
    end

    it 'sin ciudad no la manda' do
      address.update!(city: nil)
      expect { sync.push! }.to raise_error(described_class::MissingAddress, missing_message('crmzeus_missing_city'))
      expect(organization.reload.crmzeus_id).to be_nil
    end

    it 'con una ciudad que CRMZeus no tiene no la manda' do
      allow(client).to receive(:catalog).with('getLst_Ciudad', { ESTADO_ID: 6 }).and_return([])
      expect { sync.push! }.to raise_error(described_class::MissingAddress, /«Colima»/)
    end

    it 'ligado no la revisa (la actualización conserva lo de CRMZeus)' do
      organization.update!(crmzeus_id: 373_461)
      address.update_columns(street: nil, city_id: nil) # rubocop:disable Rails/SkipsModelValidations
      allow(client).to receive(:upsert_organization).and_return(created)
      expect { sync.push! }.not_to raise_error
    end
  end

  describe '.on_save' do
    let(:hook_settings) { { api_url_base: 'http://crmzeus.test', api_access_token: 't', webhook: 'http://x', webhook_id: 1 } }

    it 'sin integración no hace nada' do
      expect(described_class.on_save(organization)).to be_nil
      organization.update!(stage: :prospect)
      expect(described_class.on_save(organization)).to be_nil
    end

    it 'si CRMZeus rechaza, guarda el error y lo levanta' do
      create(:integrations_hook, account: account, app_id: 'crmzeus', settings: hook_settings)
      organization.update!(stage: :customer)
      stub_request(:post, %r{crmzeus.test/.*/v1/catalog/}).to_return(status: 200, body: [].to_json)
      { 'Pais' => { PAIS_ID: 1, NOMBRE: 'MEXICO' }, 'Estado' => { ESTADO_ID: 6, NOMBRE: 'COLIMA' }, 'Ciudad' => { CIUDAD_ID: 60, NOMBRE: 'COLIMA' } }
        .each { |name, row| stub_request(:post, %r{crmzeus.test/.*/v1/catalog/getLst_#{name}}).to_return(status: 200, body: [row].to_json) }
      stub_request(:post, %r{crmzeus.test/.*/v2/org/upd_Organizacion})
        .to_return(status: 422, body: { error: true, message: 'misma razón social' }.to_json)

      expect { described_class.on_save(organization) }.to raise_error(Crmzeus::Client::Error, 'misma razón social')
      expect(organization.reload.crmzeus_error).to eq('misma razón social')
    end
  end

  # 2026-12-19: el prospecto también se manda, como prospecto (TIPO_ORG 2, tabla PROSPECTOS de CRMZeus).
  describe 'prospectos' do
    let(:prospect_created) { { 'error' => false, 'CLIENTE_ID' => 500_001, 'CLAVE' => nil, 'CLAVE_CLIENTE_ID' => nil, 'DIR_CLI_ID' => nil } }

    before { organization.update!(stage: :prospect) }

    it 'da de alta el prospecto como prospecto, sin exigir calle ni ciudad' do
      address.delete
      allow(client).to receive(:upsert_organization).and_return(prospect_created)

      described_class.new(organization.reload, client: client).push!

      expect(client).to have_received(:upsert_organization).with(hash_including('TIPO_ORG' => 2))
      expect(client).to have_received(:upsert_organization).with(hash_excluding('CONVERT', 'CLIENTE_ID'))
      expect(organization.reload).to have_attributes(crmzeus_id: 500_001, crmzeus_key_id: nil, crmzeus_address_id: nil)
    end

    it 'ligado: lo actualiza como prospecto, sin clave ni domicilio aparte' do
      organization.update!(crmzeus_id: 500_001, crmzeus_key_id: 9, crmzeus_address_id: 9)
      allow(client).to receive(:upsert_organization).and_return(prospect_created)

      sync.push!

      expect(client).to have_received(:upsert_organization).with(hash_including('TIPO_ORG' => 2, 'CLIENTE_ID' => 500_001))
      expect(client).to have_received(:upsert_organization).with(hash_excluding('CLAVE_CLIENTE_ID', 'DIR_CLI_ID', 'CONVERT'))
    end

    it 'al convertir el prospecto ligado manda CONVERT con su CLIENTE_ID y guarda la clave y el domicilio nuevos' do
      organization.update!(crmzeus_id: 500_001)
      allow(client).to receive(:upsert_organization).and_return(created.merge('CLIENTE_ID' => 500_001))

      described_class.new(organization, client: client, target: :customer).push!

      expect(client).to have_received(:upsert_organization)
        .with(hash_including('TIPO_ORG' => 2, 'CONVERT' => true, 'CLIENTE_ID' => 500_001, 'NOMBRE_CALLE' => 'Av. Juárez'))
      expect(organization.reload).to have_attributes(crmzeus_id: 500_001, crmzeus_key_id: 373_462, crmzeus_address_id: 373_463)
    end

    it 'al convertir el prospecto ligado sí exige calle y ciudad' do
      organization.update!(crmzeus_id: 500_001)
      address.update_columns(street: nil) # rubocop:disable Rails/SkipsModelValidations
      allow(client).to receive(:upsert_organization)

      expect { described_class.new(organization.reload, client: client, target: :customer).push! }
        .to raise_error(described_class::MissingAddress)
      expect(client).not_to have_received(:upsert_organization)
    end

    it 'al convertir un prospecto sin ligar lo da de alta como cliente' do
      allow(client).to receive(:upsert_organization).and_return(created)

      described_class.new(organization, client: client, target: :customer).push!

      expect(client).to have_received(:upsert_organization).with(hash_including('TIPO_ORG' => 1))
      expect(client).to have_received(:upsert_organization).with(hash_excluding('CONVERT'))
    end
  end

  # 2026-12-19: el alta de algo que ya existe en CRMZeus regresa 409 con su id y tipo; se liga y se reenvía una vez.
  describe 'ya existía en CRMZeus (409)' do
    def exists(tipo_org, id = 600_001)
      Crmzeus::Client::Exists.new('Ya existe', crmzeus_id: id, tipo_org: tipo_org)
    end

    def answer_after(error, result)
      calls = 0
      allow(client).to receive(:upsert_organization) do
        calls += 1
        raise error if calls == 1

        result
      end
    end

    let(:linked_result) { created.merge('CLIENTE_ID' => 600_001) }

    it 'prospecto que ya existe como prospecto: lo liga y lo actualiza como prospecto' do
      organization.update!(stage: :prospect)
      answer_after(exists(2), linked_result.merge('CLAVE_CLIENTE_ID' => nil, 'DIR_CLI_ID' => nil, 'CLAVE' => nil))

      notes = sync.push!

      expect(client).to have_received(:upsert_organization).with(hash_including('TIPO_ORG' => 2, 'CLIENTE_ID' => 600_001))
      expect(organization.reload.crmzeus_id).to eq(600_001)
      type = I18n.t('organizations.errors.crmzeus_exists_prospect_word')
      expect(notes).to include(I18n.t('organizations.errors.crmzeus_exists_note', type: type, id: 600_001))
    end

    it 'al convertir, si ya existe como prospecto: lo liga y lo convierte allá con CONVERT' do
      organization.update!(stage: :prospect)
      answer_after(exists(2), linked_result)

      described_class.new(organization, client: client, target: :customer).push!

      expect(client).to have_received(:upsert_organization)
        .with(hash_including('TIPO_ORG' => 2, 'CONVERT' => true, 'CLIENTE_ID' => 600_001))
      expect(organization.reload).to have_attributes(crmzeus_id: 600_001, crmzeus_key_id: 373_462, crmzeus_address_id: 373_463)
    end

    it 'cliente que ya existe como prospecto allá: lo liga y lo convierte allá' do
      answer_after(exists(2), linked_result)

      sync.push!

      expect(client).to have_received(:upsert_organization).with(hash_including('CONVERT' => true, 'CLIENTE_ID' => 600_001))
    end

    it 'al convertir, si ya existe como cliente: lo liga y lo actualiza como cliente' do
      organization.update!(stage: :prospect)
      answer_after(exists(1), linked_result)

      described_class.new(organization, client: client, target: :customer).push!

      expect(client).to have_received(:upsert_organization).with(hash_including('TIPO_ORG' => 1, 'CLIENTE_ID' => 600_001))
      expect(client).to have_received(:upsert_organization).with(hash_excluding('CONVERT')).twice
      expect(organization.reload.crmzeus_id).to eq(600_001)
    end

    it 'prospecto de Wintook que allá es cliente: no lo liga y pide convertirlo aquí' do
      organization.update!(stage: :prospect)
      allow(client).to receive(:upsert_organization).and_raise(exists(1))

      expect { sync.push! }
        .to raise_error(Crmzeus::Client::Error, I18n.t('organizations.errors.crmzeus_exists_customer', id: 600_001))
      expect(client).to have_received(:upsert_organization).once
      expect(organization.reload.crmzeus_id).to be_nil
    end

    it 'si ese CLIENTE_ID ya está ligado a otra organización de Wintook, no liga' do
      Organization.create!(account: account, name: 'La otra', crmzeus_id: 600_001)
      allow(client).to receive(:upsert_organization).and_raise(exists(1))

      expect { sync.push! }
        .to raise_error(Crmzeus::Client::Error, I18n.t('organizations.errors.crmzeus_exists_linked', id: 600_001, name: 'La otra'))
      expect(organization.reload.crmzeus_id).to be_nil
    end

    it 'si el reenvío falla, no deja la liga' do
      calls = 0
      allow(client).to receive(:upsert_organization) do
        calls += 1
        raise(calls == 1 ? exists(1) : Crmzeus::Client::Error.new('La moneda es requerida'))
      end

      expect { sync.push! }.to raise_error(Crmzeus::Client::Error, 'La moneda es requerida')
      expect(organization.crmzeus_id).to be_nil
      expect(organization.reload.crmzeus_id).to be_nil
    end

    it 'un segundo 409 no se reintenta otra vez' do
      allow(client).to receive(:upsert_organization).and_raise(exists(1))

      expect { sync.push! }.to raise_error(Crmzeus::Client::Exists)
      expect(client).to have_received(:upsert_organization).twice
    end
  end

  it 'sabe si la cuenta tiene la integración activa' do
    expect(described_class.enabled?(account)).to be(false)
    create(:integrations_hook, account: account, app_id: 'crmzeus',
                               settings: { api_url_base: 'http://crmzeus.test', api_access_token: 't', webhook: 'http://x', webhook_id: 1 })
    expect(described_class.enabled?(account)).to be(true)
  end
end
