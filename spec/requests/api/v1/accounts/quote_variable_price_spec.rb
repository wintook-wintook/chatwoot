# frozen_string_literal: true

require 'rails_helper'

# Precio variable (2026-12-08): en la cotización, con «Cambiar precios» en el rol se cambia cualquier precio; sin él,
# solo los productos con «Precio variable» (Quotes::PriceGuard).
RSpec.describe 'Cotización: precio fijo y precio variable' do
  let(:account) { create(:account) }
  let(:supervisor) { create(:user, account: account, role: :agent) }
  let(:seller) { create(:user, account: account, role: :agent) }
  let(:fixed) { account.catalog_items.create!(name: 'Bomba 1 HP', price: 1000, kind: :product) }
  let(:variable) { account.catalog_items.create!(name: 'Instalación', price: 500, kind: :service, variable_price: true) }
  let(:contact) { create(:contact, account: account) }
  let(:base) { "/api/v1/accounts/#{account.id}/quotes" }

  def role(user, key)
    account.account_users.find_by(user: user).update!(access_role: AccessRole.for_account(account).find { |r| r.key == key })
  end

  def quote_with(user, items)
    post base, params: { quote: { contact_id: contact.id }, items: items }, headers: user.create_new_auth_token, as: :json
  end

  def line(item, price) = { catalog_item_id: item.id, description: item.name, quantity: 1, unit_price: price }

  before do
    role(supervisor, 'supervisor')
    role(seller, 'seller')
    contact.update!(owner_id: seller.id)
  end

  it 'el vendedor no cambia el precio fijo, pero sí el variable y las partidas libres' do
    quote_with(seller, [line(fixed, 900)])
    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.parsed_body['error']).to include('«Bomba 1 HP» tiene precio fijo')

    quote_with(seller, [line(fixed, 1000), line(variable, 650), { description: 'Flete', quantity: 1, unit_price: 120 }])
    expect(response).to have_http_status(:created)
    items = response.parsed_body.dig('quote', 'items')
    expect(items.map { |i| [i['unit_price'], i['price_locked']] }).to eq([[1000.0, true], [650.0, false], [120.0, false]])
  end

  it 'el supervisor (con «Cambiar precios») cambia cualquiera, y el vendedor puede volver a guardar esa cotización' do
    quote_with(supervisor, [line(fixed, 900)])
    expect(response).to have_http_status(:created)
    quote = Quote.find(response.parsed_body.dig('quote', 'id'))
    quote.update!(assignee: seller)

    patch "#{base}/#{quote.id}", params: { quote: { notes: 'ok' }, items: [line(fixed, 900)] },
                                 headers: seller.create_new_auth_token, as: :json
    expect(response).to have_http_status(:ok)
    patch "#{base}/#{quote.id}", params: { quote: { notes: 'ok' }, items: [line(fixed, 850)] },
                                 headers: seller.create_new_auth_token, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
  end

  it 'el rol del vendedor con «Cambiar precios» prendido ya puede' do
    AccessRole.for_account(account).find { |r| r.key == 'seller' }.update!(actions: { 'change_prices' => true })
    quote_with(seller, [line(fixed, 900)])
    expect(response).to have_http_status(:created)
  end
end
