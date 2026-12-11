# frozen_string_literal: true

require 'rails_helper'

# Tipo de cambio en la cotización (2026-12-08): el producto en otra moneda entra convertido; la cotización nace con el
# tipo del catálogo de Monedas y solo quien tiene «Cambiar precios» lo ajusta.
RSpec.describe 'Cotización con tipo de cambio' do
  let(:account) { create(:account) }
  let(:supervisor) { create(:user, account: account, role: :agent) }
  let(:seller) { create(:user, account: account, role: :agent) }
  let(:item) { account.catalog_items.create!(name: 'Bomba 1 HP', price: 1750, kind: :product, currency: 'MXN') }
  let(:contact) { create(:contact, account: account) }
  let(:base) { "/api/v1/accounts/#{account.id}/quotes" }

  def role(user, key)
    account.account_users.find_by(user: user).update!(access_role: AccessRole.for_account(account).find { |r| r.key == key })
  end

  def line(price)
    { catalog_item_id: item.id, description: item.name, quantity: 1, unit_price: price,
      source_currency: 'MXN', source_unit_price: 1750 }
  end

  before do
    CrmCurrency.create!(account_id: account.id, name: 'Peso', iso_code: 'MXN', is_local: true, is_default: true)
    CrmCurrency.create!(account_id: account.id, name: 'Dólar', iso_code: 'USD', fixed_exchange_rate: 17.5)
    role(supervisor, 'supervisor')
    role(seller, 'seller')
    contact.update!(owner_id: seller.id)
  end

  it 'el vendedor cotiza en dólares un producto en pesos: entra convertido con el tipo del catálogo' do
    post base, params: { quote: { contact_id: contact.id, currency: 'USD', exchange_rates: { 'USD' => 10 } }, items: [line(100)] },
               headers: seller.create_new_auth_token, as: :json
    expect(response).to have_http_status(:created)
    body = response.parsed_body['quote']
    expect(body['exchange_rates']).to eq('USD' => 17.5) # su tipo de cambio se ignora: no tiene «Cambiar precios»
    expect(body['items'].sole).to include('unit_price' => 100.0, 'source_currency' => 'MXN', 'source_unit_price' => 1750.0)

    post base, params: { quote: { contact_id: contact.id, currency: 'USD' }, items: [line(120)] },
               headers: seller.create_new_auth_token, as: :json
    expect(response).to have_http_status(:unprocessable_entity) # precio fijo: debe ser el convertido
  end

  it 'el supervisor ajusta el tipo de cambio de la cotización' do
    post base, params: { quote: { contact_id: contact.id, currency: 'USD', exchange_rates: { 'USD' => 17.0 } }, items: [line(102.94)] },
               headers: supervisor.create_new_auth_token, as: :json
    expect(response).to have_http_status(:created)
    expect(response.parsed_body.dig('quote', 'exchange_rates')).to eq('USD' => 17.0)
  end
end
