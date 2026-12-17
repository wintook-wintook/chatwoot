# frozen_string_literal: true

require 'rails_helper'

# Plan-Venta-Unidades U1 — tipos de unidad (plantillas) e Inventario de unidades: título que se arma solo, búsqueda
# por rangos y por palabra, estados, fotos con portada, CSV y el módulo apagado.
RSpec.describe 'Inventario de unidades' do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:headers) { admin.create_new_auth_token }
  let(:api) { "/api/v1/accounts/#{account.id}" }

  def add_preset(key)
    post "#{api}/unit_types", params: { preset: key }, headers: headers, as: :json
    UnitType.find(response.parsed_body.dig('unit_type', 'id'))
  end

  def create_unit(type, attrs)
    post "#{api}/inventory_units", params: { inventory_unit: attrs.merge(unit_type_id: type.id) }, headers: headers, as: :json
    response.parsed_body['inventory_unit']
  end

  def codes(params)
    get "#{api}/inventory_units", params: params, headers: headers
    response.parsed_body['inventory_units'].pluck('code')
  end

  it 'la plantilla de autos trae sus palabras y campos; agregarla dos veces no la duplica' do
    cars = add_preset('car')
    add_preset('car')
    expect(UnitType.where(account_id: account.id).count).to eq(1)
    expect(cars.words).to include('unit_plural' => 'Autos', 'visit' => 'Prueba de manejo')
    expect(cars.number_keys).to include('year', 'km')
  end

  it 'el título se arma solo con los campos del título; los números se guardan como número' do
    cars = add_preset('car')
    unit = create_unit(cars, code: 'A1', price: 230_000,
                             values: { brand: 'Kia', model: 'Forte', year: '2021', color: 'Gris plata', transmission: 'automatica', km: '45,000' })
    expect(unit['title']).to eq('Kia Forte 2021 Gris plata Automática')
    expect(unit['values']).to include('year' => 2021, 'km' => 45_000)

    lots = add_preset('lot')
    lot = create_unit(lots, values: { development: 'Los Encinos', block: '3', lot: '14', area: '160' })
    expect(lot['title']).to eq('Los Encinos Mz 3 Lote 14 160 m²')
  end

  it 'busca por rango de año y precio, por palabra («gris» trae «Gris plata»), por estado y ordena' do
    cars = add_preset('car')
    create_unit(cars, code: 'A1', price: 230_000, values: { brand: 'Kia', year: 2021, color: 'Gris plata' })
    create_unit(cars, code: 'A2', price: 150_000, values: { brand: 'VW', year: 2018, color: 'Café arena' })
    create_unit(cars, code: 'A3', price: 310_000, status: 'sold', values: { brand: 'Mazda', year: 2022, color: 'Gris' })
    base = { unit_type_id: cars.id }

    expect(codes(base.merge(fields: { year: { min: 2020 } }))).to contain_exactly('A1', 'A3')
    expect(codes(base.merge(fields: { color: { has: 'gris' } }, status: 'available'))).to eq(['A1'])
    expect(codes(base.merge(fields: { color: { has: 'cafe' } }))).to eq(['A2'])
    expect(codes(base.merge(price: { max: 250_000 }, sort: 'price_asc'))).to eq(%w[A2 A1])
    expect(response.parsed_body['counts']).to include('available' => 2, 'sold' => 0)
    get "#{api}/inventory_units", params: base, headers: headers
    expect(response.parsed_body['counts']).to include('available' => 2, 'sold' => 1)
  end

  it 'al marcarla vendida guarda la fecha; al regresarla, la quita' do
    cars = add_preset('car')
    unit = create_unit(cars, code: 'A1', values: { brand: 'Kia' })
    patch "#{api}/inventory_units/#{unit['id']}", params: { inventory_unit: { status: 'sold' } }, headers: headers, as: :json
    expect(response.parsed_body.dig('inventory_unit', 'sold_on')).to eq(Date.current.iso8601)
    patch "#{api}/inventory_units/#{unit['id']}", params: { inventory_unit: { status: 'available' } }, headers: headers, as: :json
    expect(response.parsed_body.dig('inventory_unit', 'sold_on')).to be_nil
  end

  it 'fotos: se suben varias, la portada se cambia y al quitarla vuelve a ser la primera' do
    cars = add_preset('car')
    unit = create_unit(cars, code: 'A1', values: { brand: 'Kia' })
    files = [fixture_file_upload(Rails.root.join('spec/assets/sample.png'), 'image/png'),
             fixture_file_upload(Rails.root.join('spec/assets/avatar.png'), 'image/png')]
    post "#{api}/inventory_units/#{unit['id']}/photos", params: { photos: files }, headers: headers
    photos = response.parsed_body.dig('inventory_unit', 'photos')
    expect(photos.size).to eq(2)
    expect(photos.first['cover']).to be(true)

    post "#{api}/inventory_units/#{unit['id']}/photos/#{photos.last['id']}/cover", headers: headers
    expect(response.parsed_body.dig('inventory_unit', 'photos').last['cover']).to be(true)
    delete "#{api}/inventory_units/#{unit['id']}/photos/#{photos.last['id']}", headers: headers
    expect(response.parsed_body.dig('inventory_unit', 'photos').sole['cover']).to be(true)

    pdf = fixture_file_upload(Rails.root.join('spec/assets/sample.pdf'), 'application/pdf')
    post "#{api}/inventory_units/#{unit['id']}/photos", params: { photos: [pdf] }, headers: headers
    expect(response).to have_http_status(:unprocessable_entity)
  end

  it 'CSV: exporta con las columnas del tipo e importa por clave, con los errores por renglón' do
    cars = add_preset('car')
    create_unit(cars, code: 'A1', price: 230_000, values: { brand: 'Kia' })
    get "#{api}/inventory_units/export", params: { unit_type_id: cars.id }, headers: headers
    expect(response.body).to include('Clave,Título,Estado,Precio,Moneda,Sucursal', 'Marca,Submarca')

    csv = "Clave,Estado,Precio,Marca,Año,Sucursal\nA1,apartado,\"229,000\",,,Centro\nB2,disponible,199000,Nissan,2020,Norte\nB3,rota,1,,,\n"
    file = Rack::Test::UploadedFile.new(StringIO.new(csv), 'text/csv', original_filename: 'autos.csv')
    post "#{api}/inventory_units/import", params: { unit_type_id: cars.id, file: file }, headers: headers
    expect(response.parsed_body).to include('created' => 1, 'updated' => 1)
    expect(response.parsed_body['errors'].sole).to include('line' => 4)
    a1 = InventoryUnit.find_by(code: 'A1')
    expect([a1.status, a1.price.to_i, a1.location, a1.values['brand']]).to eq(['reserved', 229_000, 'Centro', 'Kia'])
    expect(InventoryUnit.find_by(code: 'B2').title).to eq('Nissan 2020')
  end

  it 'Excel: la revisión no guarda; con las columnas que eligió el usuario, importa; un archivo sin títulos lo dice' do # rubocop:disable RSpec/MultipleExpectations
    cars = add_preset('car')
    import = lambda do |rows, extra = {}|
      data = Bi::XlsxWriter.new.sheet('Hoja', rows).to_s
      file = Rack::Test::UploadedFile.new(StringIO.new(data), 'application/octet-stream', true, original_filename: 'autos.xlsx')
      post "#{api}/inventory_units/import", params: { unit_type_id: cars.id, file: file }.merge(extra), headers: headers
      response.parsed_body
    end
    rows = [%w[MARCA TIPO PRECIO], ['Ford', 'Escape', 159_800]]
    expect(import.call(rows, preview: 'true')).to include('created' => 1, 'columns' => an_instance_of(Array))
    expect(InventoryUnit.where(account_id: account.id)).to be_empty

    expect(import.call(rows, mapping: { 0 => 'f:brand', 1 => 'f:model', 2 => 'price' }.to_json)).to include('created' => 1)
    expect(InventoryUnit.find_by(account_id: account.id).title).to eq('Ford Escape')
    get "#{api}/unit_types", headers: headers
    expect(response.parsed_body['unit_types'].sole).to include('units_count' => 1, 'available_count' => 1)

    expect(import.call([%w[foo bar], [1, 2]])['error']).to include('No reconocí ninguna columna')
    expect(response).to have_http_status(:unprocessable_entity)
    get "#{api}/inventory_units/export", params: { unit_type_id: cars.id, format_type: 'xlsx' }, headers: headers
    expect(Receivables::XlsxReader.rows(response.body).last).to include('Ford', 'Escape', 159_800.0)
  end

  it 'al editar el tipo guarda «antes / después» del título y «también le dicen» (del tipo y de sus valores)' do
    fields = [{ label: 'Manzana', type: 'text', title: true, prefix: 'Mz' },
              { label: 'Tipo', type: 'list', options: ['Pick up', 'SUV'], aliases: { 'Pick up' => 'troca, picop' } }]
    post "#{api}/unit_types", params: { unit_type: { name: 'Auto', aliases: 'carros, coches', fields: fields } }, headers: headers, as: :json
    type = UnitType.find(response.parsed_body.dig('unit_type', 'id'))
    expect(type.aliases).to eq(%w[carros coches])
    expect(type.field('manzana')).to include('prefix' => 'Mz')
    expect(type.field('tipo')['aliases']).to eq('Pick up' => %w[troca picop])
  end

  it 'un campo no puede llamarse como una columna de siempre' do
    post "#{api}/unit_types", params: { unit_type: { name: 'Casa', fields: [{ label: 'Precio', type: 'number' }] } }, headers: headers, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
  end

  it 'con el módulo «Venta de unidades» apagado, no se usa' do
    attrs = account.custom_attributes.to_h
    attrs['kontrolya'] = { 'modules' => { 'unit_sales' => { 'status' => 'active', 'enabled' => false } } }
    account.update!(custom_attributes: attrs)
    get "#{api}/inventory_units", headers: headers
    expect(response).to have_http_status(:forbidden)
    expect(response.parsed_body).to include('capability' => 'unit_inventory')
  end
end
