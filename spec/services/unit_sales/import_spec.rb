# frozen_string_literal: true

require 'rails_helper'

# Inventario de unidades › Importar (2026-12-17): lo que reportó un lote de seminuevos (unidades en blanco) y sus variantes.
RSpec.describe UnitSales::Import do
  let(:account) { create(:account) }
  let(:cars) { UnitType.create!(UnitSales::Presets.find('car').merge('account_id' => account.id)) }

  def import(data, mapping: nil) = described_class.new(account, cars, data, mapping: mapping)

  def units = InventoryUnit.where(account_id: account.id).order(:id)

  def xlsx(rows) = Bi::XlsxWriter.new.sheet('Hoja', rows).to_s

  row = %w[Kia Forte 2021 230000]
  {
    'comas' => "Marca,Submarca,Año,Precio\n#{row.join(',')}\n",
    'punto y coma (Excel en español)' => "Marca;Submarca;Año;Precio\n#{row.join(';')}\n",
    'tabulador' => "Marca\tSubmarca\tAño\tPrecio\n#{row.join("\t")}\n",
    'sep= arriba' => "sep=;\nMarca;Submarca;Año;Precio\n#{row.join(';')}\n",
    'Windows-1252' => "Marca,Submarca,Año,Precio\r\n#{row.join(',')}\r\n".encode('Windows-1252'),
    'Texto Unicode' => "\uFEFFMarca\tSubmarca\tAño\tPrecio\n#{row.join("\t")}\n".encode('UTF-16LE'),
    'renglones arriba y vacíos abajo' => "Inventario de diciembre,,,\n,,,\nMarca,Submarca,Año,Precio\n#{row.join(',')}\n,,,\n,,,\n",
    'precio con signo y comas' => "Marca;Submarca;Año;Precio\nKia;Forte;2021;\"$230,000.00\"\n"
  }.each do |name, data|
    it "lee el archivo con #{name}, sin unidades en blanco" do
      expect(import(data).call).to include(created: 1, errors: [], warnings: [])
      expect(units.sole).to have_attributes(title: 'Kia Forte 2021', price: 230_000)
      expect(units.sole.values).to eq('brand' => 'Kia', 'model' => 'Forte', 'year' => 2021)
    end
  end

  it 'Excel: sin las columnas que no usa; los números sin «.0» y el renglón del error es el de Excel' do
    data = xlsx([%w[Clave Marca Año Precio], [101, 'Kia', 2021, 230_000], [nil, nil, nil, nil], [102, 'VW', 2018, 'caro']])
    result = import(data).call
    expect(result).to include(created: 1, skipped: 0)
    expect(result[:errors]).to eq([{ line: 4, error: 'Precio «caro» no es un número' }])
    expect(units.sole).to have_attributes(code: '101', title: 'Kia 2021')
  end

  it 'el archivo de la empresa: «NO.», una letra mal y MODELO con años; avisa lo que no cuadra y lo que no reconoce' do
    data = xlsx([['NO.', 'MARCA', 'TIPO', 'MODELO', 'TRANSIMISION', 'PRECIO', 'S,P,H,S', 'COLOR'],
                 [1, 'FORD', 'ESCAPE', 2013, 'AUTOMATICA', 159_800, 'S', 'BLANCO'],
                 [2, 'DODGE', 'JOURNEY', 2016, 'AUTOMATICA', 198_000, 'S', 'PERLA']])
    preview = import(data).preview
    expect(units).to be_empty
    targets = preview[:columns].to_h { |column| [column[:header], column[:target]] }
    expect(targets).to eq('NO.' => 'code', 'MARCA' => 'f:brand', 'TIPO' => 'f:body', 'MODELO' => 'f:year',
                          'TRANSIMISION' => 'f:transmission', 'PRECIO' => 'price', 'S,P,H,S' => nil, 'COLOR' => 'f:color')
    expect(preview).to include(created: 2, updated: 0, rows: 2)
    expect(preview[:columns][2]).to include(samples: %w[ESCAPE JOURNEY], hint: a_string_including('no son de «Tipo»'))
    expect(preview[:targets]).to include({ key: 'f:model', label: 'Submarca' }, { key: 'location', label: 'Sucursal' })

    mapping = { '0' => 'code', '1' => 'f:brand', '2' => 'f:model', '3' => 'f:year', '4' => 'f:transmission', '5' => 'price', '7' => 'f:color' }
    expect(import(data, mapping: mapping).call).to include(created: 2, errors: [])
    expect(units.first).to have_attributes(code: '1', price: 159_800, title: 'FORD ESCAPE 2013 BLANCO Automática')
  end

  it 'un renglón con solo la clave o el estado no crea una unidad en blanco' do
    expect(import("Clave,Estado,Marca\n1,disponible,Kia\n2,,\n3,disponible,\n").call).to include(created: 1, skipped: 2)
    expect(units.pluck(:code)).to eq(['1'])
  end

  it 'por clave actualiza sin borrar lo vacío; repetida en el archivo cuenta igual en la revisión que al guardar' do
    import("Clave,Marca,Precio\nA1,Kia,100\n").call
    data = "Clave,Marca,Precio\na1,,200\nB2,VW,50\nB2,VW,60\n"
    expect(import(data).preview).to include(created: 1, updated: 2)
    expect(import(data).call).to include(created: 1, updated: 2)
    expect(units.map { |unit| [unit.code, unit.values['brand'], unit.price.to_i] }).to eq([['A1', 'Kia', 200], ['B2', 'VW', 60]])
  end

  it 'lo que no es número en un campo de número se avisa' do
    result = import("Marca,Kilometraje\nKia,45 mil\n").call
    expect(result).to include(created: 1, warnings: [{ line: 2, error: '«45 mil» no es un número: Kilometraje quedó vacío' }])
  end

  it 'sin títulos que reconozca, vacío, un .xls o un Excel dañado: lo dice y no crea nada' do
    ["foo,bar\n1,2\n", '', "\xD0\xCF\x11\xE0abc".b, "PK\x03\x04abc".b].each do |data|
      expect { import(data).call }.to raise_error(described_class::Invalid)
    end
    expect(units).to be_empty
  end

  it 'todo lo que descarga lo vuelve a leer igual (Excel y CSV)' do
    import("Clave,Marca,Submarca,Año,Precio,Estado,Sucursal\nA1,Kia,Forte,2021,230000.5,apartado,Centro\n").call
    before = units.sole.attributes.except('updated_at')
    file = UnitSales::Csv.new(account, cars)
    [file.xlsx, "\uFEFF#{file.export}"].each { |data| expect(import(data).call).to include(created: 0, updated: 1, errors: [], warnings: []) }
    expect(units.sole.attributes.except('updated_at')).to eq(before)
  end

  it 'cada plantilla reconoce todas sus columnas' do
    UnitSales::Presets.all.each do |preset|
      type = UnitType.create!(preset.merge('account_id' => account.id))
      headers = UnitSales::Csv.new(account, type).headers
      mapping = UnitSales::ImportColumns.new(type, [[1, headers]]).mapping
      expect(mapping.size).to eq(headers.size), preset['name']
      labels = UnitSales::ImportColumns.new(type, [[1, headers]]).targets.to_h { |target| [target[:key], target[:label]] }
      expect(mapping.values.map { |key| labels[key] }).to eq(headers)
    end
  end
end
