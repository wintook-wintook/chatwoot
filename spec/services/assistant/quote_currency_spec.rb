# frozen_string_literal: true

require 'rails_helper'

# Dali — cotizar en otra moneda: la partida del catálogo entra convertida con el tipo de cambio de Monedas.
RSpec.describe Assistant::QuoteCurrency do
  let(:account) { create(:account) }
  let(:user) { create(:user, account: account, role: :administrator) }
  let(:admin) { Access::Grant.new(nil, nil) }
  let(:contact) { create(:contact, account: account) }
  let(:tools) { Assistant::Tools.new(account: account, user: user, grant: admin, zone: Time.zone) }
  let(:executor) { Assistant::Executor.new(account: account, user: user, grant: admin, zone: Time.zone) }
  let!(:service) { account.catalog_items.create!(name: 'Mantenimiento', kind: :service, price: 1750, currency: 'MXN') }

  def propose(currency)
    tools.call('propose_create_quote', { 'contact_id' => contact.id, 'currency' => currency,
                                         'items' => [{ 'catalog_item_id' => service.id, 'quantity' => 1 }] })
  end

  before do
    CrmCurrency.create!(account_id: account.id, name: 'Peso', iso_code: 'MXN', is_local: true, is_default: true)
  end

  it 'en dólares: entra convertido y así se crea (con su precio de origen)' do
    CrmCurrency.create!(account_id: account.id, name: 'Dólar', iso_code: 'USD', fixed_exchange_rate: 17.5)
    proposal = propose('USD')[:proposal]
    expect(proposal['labels']['items'].pluck('unit_price')).to eq([100.0])

    executor.call('create_quote', proposal['payload'])
    quote = account.quotes.last
    expect(quote).to have_attributes(currency: 'USD')
    expect(quote.items.sole).to have_attributes(unit_price: 100, source_currency: 'MXN', source_unit_price: 1750)
  end

  it 'sin tipo de cambio le dice que lo capturen' do
    result = propose('USD')
    expect(result[:result][:error]).to include('Falta el tipo de cambio de USD')
  end

  it 'en su moneda no convierte nada' do
    expect(propose('MXN')[:proposal]['labels']['items'].pluck('unit_price')).to eq([1750.0])
  end
end
