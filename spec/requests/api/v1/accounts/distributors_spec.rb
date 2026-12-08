# frozen_string_literal: true

require 'rails_helper'

# Rol «Distribuidor» (2026-12-03): como el vendedor pero más cerrado. Cotiza con su lista de precios (sin cambiar el
# precio ni la condición de pago; descuento libre; el formato sí lo elige desde 2026-12-08), no entra a Catálogos y en Clientes no convierte a
# cliente, no importa/exporta ni cambia crédito o responsable.
RSpec.describe 'Distribuidor' do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:distributor) { create(:user, account: account, role: :agent) }
  let(:list) { account.crm_lookups.create!(kind: :price_list, name: 'Precio distribuidor', for_distributors: true) }
  let(:item) { account.catalog_items.create!(name: 'Bomba 1 HP', price: 1000, kind: :product) }
  let(:other) { account.catalog_items.create!(name: 'Filtro', price: 300, kind: :product) }
  let(:contact) { create(:contact, account: account, name: 'Ferretería Norte') }
  let(:base) { "/api/v1/accounts/#{account.id}" }
  let(:headers) { distributor.create_new_auth_token }

  before do
    role = AccessRole.for_account(account).find { |r| r.key == 'distributor' }
    account.account_users.find_by(user: distributor).update!(access_role: role)
    CatalogItemPrice.create!(account: account, catalog_item: item, price_list_id: list.id, price: 800)
    other
    contact.update!(owner_id: distributor.id)
  end

  it 'la cuenta trae el rol (5 roles) y el distribuidor sabe con qué lista cotiza' do
    expect(AccessRole.for_account(account).map(&:key)).to include('distributor')
    get '/api/v1/profile', headers: headers, as: :json
    access = response.parsed_body['accounts'].find { |a| a['id'] == account.id }['access']
    expect(access).to include('role' => 'distributor', 'price_list_id' => list.id)
  end

  it 'cotiza al precio de su lista, con descuento libre; lo bloqueado se ignora y no hay conceptos libres' do
    post "#{base}/quotes", params: { quote: { contact_id: contact.id, payment_term_id: 999, price_list_id: nil },
                                     items: [{ catalog_item_id: item.id, description: 'Bomba', quantity: 2,
                                               unit_price: 1, discount_percent: 15 }] },
                           headers: headers, as: :json
    expect(response).to have_http_status(:created)
    quote = Quote.find(response.parsed_body.dig('quote', 'id'))
    expect(quote).to have_attributes(price_list_id: list.id, payment_term_id: nil, assignee_id: distributor.id)
    expect(quote.items.sole).to have_attributes(unit_price: 800, discount_percent: 15)

    patch "#{base}/quotes/#{quote.id}", params: { quote: { notes: 'x' }, items: [{ description: 'Libre', quantity: 1, unit_price: 5 }] },
                                        headers: headers, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
  end

  it 'en el catálogo ve todo: su precio de lista o, si no está en su lista, el de venta; sin costo; no lo edita' do
    get "#{base}/catalog_items", headers: headers, as: :json
    rows = response.parsed_body['catalog_items'].index_by { |r| r['name'] }
    expect(rows.keys).to contain_exactly('Bomba 1 HP', 'Filtro')
    expect(rows['Bomba 1 HP']).to include('price' => 800.0, 'cost' => nil)
    expect(rows['Filtro']).to include('price' => 300.0, 'quote_price' => 300.0)
    patch "#{base}/catalog_items/#{item.id}", params: { catalog_item: { price: 1 } }, headers: headers, as: :json
    expect(response).to have_http_status(:unauthorized).or have_http_status(:forbidden)
  end

  it 'cotiza un producto que no está en su lista al precio de venta (y sin lista, también)' do
    post "#{base}/quotes", params: { quote: { contact_id: contact.id },
                                     items: [{ catalog_item_id: other.id, description: 'Filtro', quantity: 1, unit_price: 1 }] },
                           headers: headers, as: :json
    expect(response).to have_http_status(:created)
    expect(Quote.find(response.parsed_body.dig('quote', 'id')).items.pick(:unit_price)).to eq(300)
  end

  it 'en Clientes: no convierte a cliente, no exporta, no cambia crédito; lo que crea queda suyo y como prospecto' do
    post "#{base}/organizations", params: { organization: { name: 'Ferretería Sur', credit_limit: 5000 }, stage: 'customer' },
                                  headers: headers, as: :json
    org = Organization.find(response.parsed_body.dig('organization', 'id'))
    expect(org).to have_attributes(owner_id: distributor.id, stage: 'prospect', credit_limit: 0)

    post "#{base}/organizations/#{org.id}/change_stage", params: { stage: 'customer' }, headers: headers, as: :json
    expect(response).to have_http_status(:unauthorized).or have_http_status(:forbidden)
    get "#{base}/organizations/export", headers: headers
    expect(response).to have_http_status(:unauthorized).or have_http_status(:forbidden)
    patch "#{base}/organizations/#{org.id}", params: { organization: { credit_limit: 9000, notes: 'ok' } }, headers: headers, as: :json
    expect(org.reload).to have_attributes(credit_limit: 0, notes: 'ok')
  end

  it 'precio variable: el distribuidor sí le pone su precio; al fijo, el de su lista' do
    variable = account.catalog_items.create!(name: 'Instalación', price: 500, kind: :service, variable_price: true)
    CatalogItemPrice.create!(account: account, catalog_item: variable, price_list_id: list.id, price: 450)
    post "#{base}/quotes", params: { quote: { contact_id: contact.id },
                                     items: [{ catalog_item_id: item.id, description: 'Bomba', quantity: 1, unit_price: 1 },
                                             { catalog_item_id: variable.id, description: 'Instalación', quantity: 1,
                                               unit_price: 600 }] },
                           headers: headers, as: :json
    expect(response).to have_http_status(:created)
    expect(Quote.find(response.parsed_body.dig('quote', 'id')).items.order(:position).pluck(:unit_price)).to eq([800, 600])
  end

  it 'elige el formato de su cotización, pero ningún formato le enseña el costo' do
    item.update!(cost: 300)
    settings = { blocks: [{ key: 'items', on: true }],
                 items: { custom_columns: [{ label: 'Margen', formula: '(precio - costo) * cantidad', format: 'money', decimals: 0 },
                                           { label: 'Desc. %', formula: 'descuento', format: 'percent', decimals: 1 }] } }
    format = account.quote_formats.create!(name: 'Con margen', settings: settings)
    post "#{base}/quotes", params: { quote: { contact_id: contact.id, quote_format_id: format.id },
                                     items: [{ catalog_item_id: item.id, description: 'Bomba', quantity: 3, discount_percent: 10 }] },
                           headers: headers, as: :json
    expect(response).to have_http_status(:created)
    quote = Quote.find(response.parsed_body.dig('quote', 'id'))
    expect(quote.quote_format_id).to eq(format.id)

    html = ApplicationController.render(partial: 'quotes/document', locals: { doc: Quotes::Document.new(quote.reload) })
    expect(html).to include('Margen', 'Desc. %', '10.0%')
    expect(html).not_to include('$1,500 MXN') # (800 - 300) × 3: el costo no se cuela por la fórmula

    quote.update!(assignee: admin) # la de un vendedor sí lo calcula
    html = ApplicationController.render(partial: 'quotes/document', locals: { doc: Quotes::Document.new(quote.reload) })
    expect(html).to include('$1,500 MXN')
  end

  it 'su cotización siempre usa la lista de su cuenta, también al editar una que traía otra' do
    quote = account.quotes.create!(contact: contact, assignee: distributor, currency: 'MXN', price_list_id: nil)
    patch "#{base}/quotes/#{quote.id}", params: { quote: { price_list_id: nil, notes: 'x' },
                                                  items: [{ catalog_item_id: item.id, description: 'Bomba', quantity: 1 }] },
                                        headers: headers, as: :json
    expect(response).to have_http_status(:ok)
    expect(quote.reload.price_list_id).to eq(list.id)
    expect(quote.items.sole.unit_price).to eq(800)
  end
end
