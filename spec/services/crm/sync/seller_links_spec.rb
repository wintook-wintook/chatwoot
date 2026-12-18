# frozen_string_literal: true

require 'rails_helper'

# CrmZeus S1 corregido — vendedores del ERP ↔ usuarios de la cuenta.
RSpec.describe Crm::Sync::SellerLinks do
  let(:account) { create(:account) }
  let(:laura) { create(:user, account: account, name: 'Laura') }
  let(:jorge) { create(:user, account: account, name: 'Jorge') }
  let(:links) { described_class.new(account, [{ 'erp_id' => '1', 'name' => 'LAURA' }, { 'erp_id' => '2', 'name' => 'JORGE' }]) }

  def linked
    account.account_users.reload.where.not(erp_seller_id: nil).pluck(:user_id, :erp_seller_id).to_h
  end

  it 'guarda, intercambia y quita ligas; no toca crm_sellers' do
    links.save!([{ 'erp_id' => '1', 'user_id' => laura.id }, { 'erp_id' => '2', 'user_id' => jorge.id }])
    expect(linked).to eq(laura.id => '1', jorge.id => '2')

    links.save!([{ 'erp_id' => '1', 'user_id' => jorge.id }, { 'erp_id' => '2', 'user_id' => laura.id }])
    expect(linked).to eq(laura.id => '2', jorge.id => '1')

    links.save!([{ 'erp_id' => '1', 'user_id' => jorge.id }, { 'erp_id' => '2', 'user_id' => nil }])
    expect(linked).to eq(jorge.id => '1')
    expect(account.crm_sellers.where.not(erp_id: nil)).to be_empty
  end

  it 'rechaza repetidos, vendedores que no existen y usuarios de otra cuenta, sin cambiar nada' do
    links.save!([{ 'erp_id' => '1', 'user_id' => laura.id }])
    other = create(:user, account: create(:account))
    [
      [[{ 'erp_id' => '1', 'user_id' => jorge.id }, { 'erp_id' => '2', 'user_id' => jorge.id }], /solo puede tener un vendedor/],
      [[{ 'erp_id' => '1', 'user_id' => jorge.id }, { 'erp_id' => '1', 'user_id' => laura.id }], /más de una vez/],
      [[{ 'erp_id' => '99', 'user_id' => jorge.id }], /ya no existe en el ERP/],
      [[{ 'erp_id' => '1', 'user_id' => other.id }], /ya no pertenece a la cuenta/]
    ].each { |bad, message| expect { links.save!(bad) }.to raise_error(Crm::Sync::Error, message) }
    expect(linked).to eq(laura.id => '1')
  end
end
