require 'rails_helper'

RSpec.describe Crmzeus::CustomerSync do
  let(:account) { create(:account) }
  let(:organization) { Organization.create!(account: account, name: 'Wintook Prueba 199261') }
  let(:client) { instance_double(Crmzeus::Client, catalog: []) }
  let(:sync) { described_class.new(organization, client: client) }
  let(:created) { { 'error' => false, 'CLIENTE_ID' => 373_461, 'CLAVE' => 'WT199261', 'CLAVE_CLIENTE_ID' => 373_462, 'DIR_CLI_ID' => 373_463 } }

  it 'da de alta y guarda la liga y la clave final que regresa CRMZeus' do
    allow(client).to receive(:upsert_organization).and_return(created)

    expect(sync.push!).to eq([])
    expect(client).to have_received(:upsert_organization).with(hash_including('TIPO_ORG' => 1, 'NOMBRE_COMERCIAL' => 'Wintook Prueba 199261'))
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

  describe '.on_save' do
    let(:hook_settings) { { api_url_base: 'http://crmzeus.test', api_access_token: 't', webhook: 'http://x', webhook_id: 1 } }

    it 'no hace nada con un prospecto o sin integración' do
      expect(described_class.on_save(organization)).to be_nil
      organization.update!(stage: :customer)
      expect(described_class.on_save(organization)).to be_nil
    end

    it 'si CRMZeus rechaza, guarda el error y lo levanta' do
      create(:integrations_hook, account: account, app_id: 'crmzeus', settings: hook_settings)
      organization.update!(stage: :customer)
      stub_request(:post, %r{crmzeus.test/.*/v1/catalog/}).to_return(status: 200, body: [].to_json)
      stub_request(:post, %r{crmzeus.test/.*/v2/org/upd_Organizacion})
        .to_return(status: 422, body: { error: true, message: 'misma razón social' }.to_json)

      expect { described_class.on_save(organization) }.to raise_error(Crmzeus::Client::Error, 'misma razón social')
      expect(organization.reload.crmzeus_error).to eq('misma razón social')
    end
  end

  it 'sabe si la cuenta tiene la integración activa' do
    expect(described_class.enabled?(account)).to be(false)
    create(:integrations_hook, account: account, app_id: 'crmzeus',
                               settings: { api_url_base: 'http://crmzeus.test', api_access_token: 't', webhook: 'http://x', webhook_id: 1 })
    expect(described_class.enabled?(account)).to be(true)
  end
end
