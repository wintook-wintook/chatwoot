# frozen_string_literal: true

require 'rails_helper'

# CrmZeus S1 — huella de la empresa del ERP y «Desligar todo».
RSpec.describe Crm::Sync::CompanyGuard do
  let(:account) { create(:account) }
  let(:setting) { CrmSetting.for_account(account).tap(&:save!) }
  let(:guard) { described_class.new(setting) }
  let(:panchitos) { { 'guid' => 'abc', 'rfc' => 'AAA010101AAA', 'name' => 'Panchitos Corp.' } }

  it 'la primera vez guarda la huella; la misma empresa pasa aunque cambie el nombre' do
    guard.check!(panchitos, 'contpaq')
    expect(setting.reload.erp_fingerprint).to include('guid' => 'abc', 'erp_type' => 'contpaq')
    expect { guard.check!(panchitos.merge('name' => 'Panchitos SA'), 'contpaq') }.not_to raise_error
  end

  it 'otra empresa u otro ERP se detienen' do
    guard.check!(panchitos, 'contpaq')
    expect { guard.check!(panchitos.merge('guid' => 'xyz', 'name' => 'Otra'), 'contpaq') }
      .to raise_error(described_class::Mismatch, /otra empresa \(Otra, RFC AAA010101AAA\); lo sincronizado es de Panchitos/)
    expect { guard.check!(panchitos, 'microsip') }.to raise_error(described_class::Mismatch)
  end

  it 'sin id de empresa compara el RFC' do
    guard.check!(panchitos.merge('guid' => nil), 'sae')
    expect { guard.check!(panchitos.merge('guid' => nil, 'rfc' => 'aaa010101aaa'), 'sae') }.not_to raise_error
    expect { guard.check!(panchitos.merge('guid' => nil, 'rfc' => 'BBB'), 'sae') }.to raise_error(described_class::Mismatch)
  end

  it 'pide una conexión activa' do
    expect { guard.connection }.to raise_error(Crm::Sync::Error, /Sistema administrativo \(ERP\)/)
  end

  it 'desligar todo borra las ligas y la huella, y conserva los datos' do
    Crm::DefaultCatalogs.ensure!(account)
    guard.check!(panchitos, 'contpaq')
    Crm::Sync::CatalogWriter.new(account).write('ratings', 'erp_id' => '1', 'name' => 'Oro')
    links = Crm::Sync::Links.new(account)
    expect(links.count).to eq(1)

    links.unlink_all!
    expect(links.count).to eq(0)
    expect(account.crm_lookups.rating.find_by!(name: 'Oro').erp_id).to be_nil
    expect(setting.reload.erp_fingerprint).to be_nil
  end
end
