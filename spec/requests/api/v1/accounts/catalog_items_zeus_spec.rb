# frozen_string_literal: true

require 'rails_helper'

# Migración CRM Zeus — el producto de Kontrolya con los campos del artículo de Zeus: estatus, nombre único, por
# catalogar, kits (desglosados al cotizar), precios por lista e impuestos adicionales (IEPS).
RSpec.describe 'Catalog Items API · campos de CRM Zeus' do
  let(:account) { create(:account) }
  let(:admin)   { create(:user, account: account, role: :administrator) }
  let(:contact) { create(:contact, account: account) }
  let(:url)     { "/api/v1/accounts/#{account.id}/catalog_items" }
  let(:list)    { CrmLookup.create!(account: account, kind: :price_list, name: 'Mayoreo') }
  let(:iva)     { account.tax_rates.create!(name: 'IVA 16 %', kind: :transfer, percent: 16) }
  let(:ieps)    { account.tax_rates.create!(name: 'IEPS 8 %', kind: :transfer, percent: 8) }

  def item(attrs = {})
    account.catalog_items.create!({ name: 'Tornillo', kind: :product, price: 10 }.merge(attrs))
  end

  it 'el estatus y «activo» van juntos, y el nombre no se repite' do
    product = item
    product.update!(status: 'inactive')
    expect(product.reload.active).to be(false)
    product.update!(active: true)
    expect(product.reload.status).to eq('active')

    post url, params: { catalog_item: { name: 'TORNILLO', price: 5 } }, headers: admin.create_new_auth_token, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
  end

  it 'lo que tiene las ventas suspendidas no se ofrece al cotizar' do
    item(name: 'Activo')
    item(name: 'Suspendido', status: 'sales_suspended')
    get url, params: { sellable: 'true' }, headers: admin.create_new_auth_token, as: :json
    expect(response.parsed_body['catalog_items'].pluck('name')).to eq(['Activo'])
  end

  it 'guarda el kit con sus componentes y su precio por lista' do
    tornillo = item
    llave = item(name: 'Llave', price: 50)
    post url, params: { catalog_item: { name: 'Kit de armado', price: 100, is_kit: true,
                                        components: [{ component_id: tornillo.id, quantity: 4, units_editable: true },
                                                     { component_id: llave.id, quantity: 1 }],
                                        prices: [{ price_list_id: list.id, price: 90 }] } },
              headers: admin.create_new_auth_token, as: :json
    expect(response).to have_http_status(:created)
    body = response.parsed_body['catalog_item']
    expect(body['components'].pluck('name', 'per_kit')).to eq([['Tornillo', 4.0], ['Llave', 1.0]])
    expect(body['prices'].first).to include('price_list_name' => 'Mayoreo', 'price' => 90.0)
  end

  it 'la moneda sale del catálogo de monedas; el código se copia y el precio por lista puede llevar la suya' do
    get "/api/v1/accounts/#{account.id}/catalog_parameters", headers: admin.create_new_auth_token, as: :json
    mxn = response.parsed_body['currencies'].find { |c| c['iso_code'] == 'MXN' }
    expect(mxn).to include('is_default' => true)
    usd = CrmCurrency.create!(account_id: account.id, name: 'Dólar', iso_code: 'USD')

    post url, params: { catalog_item: { name: 'Licencia', price: 100, currency_id: usd.id,
                                        prices: [{ price_list_id: list.id, price: 1800, currency_id: mxn['id'] }] } },
              headers: admin.create_new_auth_token, as: :json
    body = response.parsed_body['catalog_item']
    expect(body).to include('currency' => 'USD', 'currency_id' => usd.id)
    expect(body['prices'].first).to include('currency' => 'MXN', 'currency_id' => mxn['id'])

    expect(item(name: 'Importado', currency: 'EUR').crm_currency).to have_attributes(iso_code: 'EUR', name: 'Euro')
    sin_clave = CrmCurrency.create!(account_id: account.id, name: 'Sin clave')
    post url, params: { catalog_item: { name: 'X', currency_id: sin_clave.id } }, headers: admin.create_new_auth_token, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
  end

  it 'como en Zeus, el precio del producto es el de la lista predeterminada (y lo que se crea sin listas deja su renglón)' do
    default = CatalogPriceLists.default_for(account)
    expect(default).to have_attributes(name: 'Precio de lista', is_default: true)

    post url, params: { catalog_item: { name: 'Bomba', prices: [{ price_list_id: default.id, price: 1200 },
                                                                { price_list_id: list.id, price: 1000 }] } },
              headers: admin.create_new_auth_token, as: :json
    bomba = CatalogItem.find(response.parsed_body.dig('catalog_item', 'id'))
    expect(bomba.price).to eq(1200)
    expect(bomba.list_prices.pluck(:price_list_id)).to contain_exactly(default.id, list.id)

    sin_listas = account.catalog_items.create!(name: 'Válvula', price: 300)
    expect(sin_listas.list_prices.find_by(price_list_id: default.id).price).to eq(300)
    sin_listas.update!(price: 350)
    expect(sin_listas.list_prices.find_by(price_list_id: default.id).price).to eq(350)
  end

  it '«Inventariable» decide el tipo (sin marcar = servicio) y del tipo que llega solo (CSV, API) sale «Inventariable»' do
    item = account.catalog_items.create!(name: 'Instalación', price: 100, is_stockable: false)
    expect(item.kind).to eq('service')
    item.update!(is_stockable: true)
    expect(item.reload.kind).to eq('product')
    refaccion = account.catalog_items.create!(name: 'Filtro', price: 50, kind: :part)
    expect(refaccion).to have_attributes(kind: 'part', is_stockable: true)
    expect(account.catalog_items.of_kind('product')).to include(item, refaccion)
    expect(account.catalog_items.create!(name: 'Asesoría', price: 1, kind: :service).is_stockable).to be(false)
  end

  it 'un kit no puede llevar otro kit' do
    kit = item(name: 'Kit A', is_kit: true)
    post url, params: { catalog_item: { name: 'Kit B', is_kit: true, components: [{ component_id: kit.id, quantity: 1 }] } },
              headers: admin.create_new_auth_token, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
    expect(account.catalog_items.where(name: 'Kit B')).not_to exist
  end

  it 'la cotización toma la lista de precios, suma el IEPS y desglosa el kit; la partida libre queda por catalogar' do
    kit = item(name: 'Kit', price: 100, is_kit: true, tax_rate: iva, extra_tax_rate_ids: [ieps.id])
    kit.kit_components.create!(component: item, quantity: 2)
    kit.list_prices.create!(price_list: list, price: 80)
    expect(kit.reload.price_in(list.id)).to eq(80)

    post "/api/v1/accounts/#{account.id}/quotes",
         params: { quote: { contact_id: contact.id, price_list_id: list.id },
                   items: [{ catalog_item_id: kit.id, description: 'Kit', quantity: 3, unit_price: 80, tax_percent: 16,
                             extra_taxes: kit.quote_extra_taxes, components: kit.quote_components(3) },
                           { description: 'Cable especial', quantity: 1, unit_price: 30, add_to_catalog: true }] },
         headers: admin.create_new_auth_token, as: :json
    quote = response.parsed_body['quote']
    expect(quote['price_list_id']).to eq(list.id)
    expect(quote['tax_total']).to eq(57.6) # 240 × 24 %
    expect(quote['items'].first['components'].first).to include('name' => 'Tornillo', 'quantity' => 6.0)

    nuevo = account.catalog_items.find_by(name: 'Cable especial')
    expect(nuevo).to be_uncatalogued
    get url, params: { catalog_status: 'uncatalogued' }, headers: admin.create_new_auth_token, as: :json
    expect(response.parsed_body['meta']['uncatalogued']).to eq(1)

    post "#{url}/#{nuevo.id}/catalog", headers: admin.create_new_auth_token, as: :json
    expect(nuevo.reload).to be_catalogued
  end
end
