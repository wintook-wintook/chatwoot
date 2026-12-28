# frozen_string_literal: true

require 'rails_helper'

# La búsqueda del agente en el Inventario de unidades: entiende cómo escribe el cliente en cualquier giro (las palabras salen
# de los tipos y del inventario de cada cuenta) y no ofrece «parecido» lo que no comparte nada con lo que pidió.
RSpec.describe UnitSales::AgentSearch do
  let(:account) { create(:account) }

  def type(preset) = UnitType.create!(UnitSales::Presets.find(preset).merge('account_id' => account.id))

  def unit(type, code, price, values, status: :available)
    InventoryUnit.create!(account: account, unit_type: type, code: code, price: price, status: status, values: values)
  end

  def find(words, **params) = described_class.new(account).call(words: words, **params)

  def codes(words, **params) = find(words, **params)[:units].map(&:code).sort

  describe 'autos' do
    before do
      cars = type('car')
      unit(cars, 'A1', 198_000, { brand: 'Chevrolet', model: 'Tornado', year: 2019, color: 'BLANCO', body: 'Pick up', transmission: 'Manual' })
      unit(cars, 'A2', 330_000, { brand: 'Ford', model: 'Ranger', year: 2021, color: 'ROJA', body: 'Pick up', transmission: 'AUTOMATICO' })
      unit(cars, 'A3', 315_000, { brand: 'Toyota', model: 'Corolla', year: 2021, color: 'Rojo', body: 'Sedán', transmission: 'Automática' })
      unit(cars, 'A4', 280_000, { brand: 'Toyota', model: 'Tacoma', year: 2019, color: 'Gris', body: 'Pick up' }, status: :sold)
    end

    it 'plurales, espacios de más o de menos y faltas de dedo: son pick ups, sin aflojar la búsqueda' do
      ['pick up', 'pick ups', 'pickups', 'pick-ups', 'picups', 'trocas'].each do |words|
        result = find(words)
        expect(result[:units].map(&:code)).to match_array(%w[A1 A2]), words
        expect(result[:relaxed]).to be_empty, words
      end
    end

    it 'masculino y femenino, en lo que dice el cliente y en lo capturado' do
      expect(codes('automático')).to eq(%w[A2 A3])
      expect(codes('automática')).to eq(%w[A2 A3])
      expect(codes('rojos')).to eq(%w[A2 A3])
      expect(codes('troca blanca')).to eq(%w[A1])
    end

    it 'una falta de dedo en una marca se corrige y lo dice; una marca que no existe no se convierte en otra' do
      expect(find('toyta')).to include(corrected: { 'toyta' => 'toyota' }, relaxed: [])
      expect(find('teslas')).to include(units: [], total: 0, unknown: ['teslas'])
    end

    it 'sin nada en común no hay parecido (antes salían las primeras del inventario); con algo en común, sí' do
      expect(codes('tesla')).to be_empty
      expect(codes('tesla', price: { 'max' => 200_000 })).to eq(%w[A1])
      expect(codes('tesla roja')).to eq(%w[A2 A3])
    end

    it 'de una que ya se vendió ofrece las de su clase' do
      result = find('tacoma')
      expect(result[:units].map(&:code)).to match_array(%w[A1 A2])
      expect(result[:relaxed].join).to include('tacoma ya no está disponible')
    end

    it 'similar: false no afloja nada' do
      expect(codes('ranger blanca', similar: false)).to be_empty
      expect(codes('ranger blanca')).to eq(%w[A2])
    end

    it 'except: las que ya se le dieron no salen, el total es el de siempre y left las que faltan' do
      first = find('', limit: 2)
      rest = find('', limit: 2, except: first[:units].map(&:id))
      expect(rest).to include(total: 3, left: 1)
      expect(rest[:units] & first[:units]).to be_empty
    end

    it '«todo el inventario» no es una palabra que falte' do
      expect(find('todo el inventario completo')).to include(total: 3, relaxed: [])
    end
  end

  it 'terrenos: «terreno campestres», «predios» y una falta de dedo en el desarrollo' do
    lots = type('lot')
    unit(lots, 'L1', 450_000, { development: 'Las Palmas', block: '3', lot: '12', area: 160, land_use: 'Campestre' })
    unit(lots, 'L2', 650_000, { development: 'El Mirador', block: '1', lot: '4', area: 200, land_use: 'Habitacional' })
    expect(codes('terrenos campestres')).to eq(%w[L1])
    expect(codes('predios')).to eq(%w[L1 L2])
    expect(codes('mirado')).to eq(%w[L2])
    expect(codes('lote industrial')).to be_empty
  end

  it 'casas y autos en la misma cuenta: pedir «casas» no trae autos aunque no haya de la zona' do
    unit(type('car'), 'A1', 200_000, { brand: 'Kia', model: 'Rio', year: 2019, body: 'Sedán' })
    homes = type('property')
    unit(homes, 'C1', 2_000_000, { kind: 'Casa', neighborhood: 'Centro', bedrooms: 3 })
    unit(homes, 'C2', 1_500_000, { kind: 'Departamento', neighborhood: 'Chapalita', bedrooms: 2 })
    expect(codes('departamentos')).to eq(%w[C2])
    expect(codes('casas')).to eq(%w[C1])
    expect(codes('casas en Tlaquepaque')).to eq(%w[C1])
  end
end
