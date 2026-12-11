# frozen_string_literal: true

require 'rails_helper'

# CrmZeus S0 corregido — las ligas con el ERP viven en las tablas de develop (organizations, catalog_items) y el
# vendedor del ERP en account_users.erp_seller_id. «Desligar todo» las borra y conserva los datos.
RSpec.describe Crm::Sync::Links do
  let(:account) { create(:account) }
  let(:links) { described_class.new(account) }
  let!(:org) { account.organizations.create!(name: 'Acme', erp_id: '10', erp_synced_at: Time.current) }
  let!(:item) { account.catalog_items.create!(name: 'Playera', price: 100, erp_id: '20', erp_synced_at: Time.current) }
  let!(:seller) { create(:user, account: account, role: :agent).account_users.find_by!(account: account) }

  before { seller.update!(erp_seller_id: '3') }

  it 'cuenta y borra las ligas de organizaciones, productos y vendedores' do
    expect(links.count).to eq(3)
    links.unlink_all!
    expect([org.reload.erp_id, org.erp_synced_at, item.reload.erp_id, seller.reload.erp_seller_id]).to all(be_nil)
    expect(links.count).to eq(0)
    expect(account.organizations.count + account.catalog_items.count).to eq(2)
  end

  it 'el id del ERP no se repite en la cuenta, pero sí en otra' do
    expect { account.catalog_items.create!(name: 'Gorra', price: 1, erp_id: '20') }.to raise_error(ActiveRecord::RecordNotUnique)
    expect { create(:user, account: account, role: :agent).account_users.first.update!(erp_seller_id: '3') }
      .to raise_error(ActiveRecord::RecordNotUnique)
    expect(create(:account).catalog_items.create!(name: 'Gorra', price: 1, erp_id: '20')).to be_persisted
  end
end
