# frozen_string_literal: true

require 'rails_helper'

# CrmZeus K0.3 — características con sus valores (master2 `apiCrm/characteristics`) y su uso en el artículo
# (ARTICULOS_DETALLES), ahora en catalog_items (S0 corregido).
RSpec.describe CrmCharacteristic do
  let(:account) { create(:account) }

  def characteristic(name, values = [])
    account.crm_characteristics.create!(name: name, values_attributes: values.map { |value| { name: value } })
  end

  it 'el nombre no se repite en la cuenta, sin importar mayúsculas ni acentos' do
    characteristic('Color')
    expect(account.crm_characteristics.build(name: ' CÓLOR ')).not_to be_valid
    expect(account.crm_characteristics.build(name: 'Talla')).to be_valid
    expect(create(:account).crm_characteristics.build(name: 'Color')).to be_valid
  end

  it 'los valores se guardan con ella y su nombre no se repite dentro de la característica' do
    color = characteristic('Color', %w[Rojo Azul])
    expect(color.values.pluck(:name)).to contain_exactly('Rojo', 'Azul')

    color.assign_attributes(values_attributes: [{ name: 'rojo', code: 'R' }])
    expect(color).not_to be_valid
    expect(color.errors.full_messages.join).to include('nombres repetidos: «Rojo»')

    red = color.values.find_by!(name: 'Rojo')
    expect(color.reload.update(values_attributes: [{ id: red.id, _destroy: true }, { name: 'ROJO', code: ' ro ' }])).to be(true)
    expect(color.values.reload.map { |value| [value.name, value.code] }).to contain_exactly(['Azul', nil], %w[ROJO ro])
    expect(characteristic('Talla', %w[Rojo])).to be_persisted
  end

  it 'la clave tampoco se repite en la característica (sin mayúsculas), pero sí entre características' do
    color = account.crm_characteristics.build(name: 'Color', values_attributes: [{ name: 'Rojo', code: 'R' }, { name: 'Rosa', code: 'r ' }])
    expect(color).not_to be_valid
    expect(color.errors.full_messages.join).to include('claves repetidas: «R»')

    characteristic('Color', []).update!(values_attributes: [{ name: 'Rojo', code: 'R' }, { name: 'Azul' }, { name: 'Verde' }])
    expect(account.crm_characteristics.create(name: 'Talla', values_attributes: [{ name: 'Regular', code: 'R' }])).to be_persisted
  end

  it 'los valores salen en el orden capturado' do
    size = account.crm_characteristics.create!(name: 'Talla', values_attributes: [{ name: 'Chica', position: 0 }, { name: 'Mediana', position: 1 },
                                                                                  { name: 'Grande', position: 2 }])
    expect(size.reload.values.map(&:name)).to eq(%w[Chica Mediana Grande])
    large = size.values.last
    size.update!(values_attributes: [{ id: large.id, position: 0 }, { id: size.values.first.id, position: 1 },
                                     { id: size.values.second.id, position: 2 }])
    expect(size.reload.values.map(&:name)).to eq(%w[Grande Chica Mediana])
  end

  it 'el valor pide nombre (20) y la clave es opcional (3)' do
    color = account.crm_characteristics.build(name: 'Color', values_attributes: [{ name: '' }])
    expect(color).not_to be_valid
    color = account.crm_characteristics.build(name: 'Color', values_attributes: [{ name: 'Rojo', code: 'ROJO' }])
    expect(color).not_to be_valid
  end

  describe 'en el producto (catalog_items)' do
    let(:color) { characteristic('Color', %w[Rojo]) }
    let(:size) { characteristic('Talla', %w[CH]) }

    def article(attrs = {})
      account.catalog_items.create!({ name: 'Playera', uses_characteristics: true }.merge(attrs))
    end

    it 'guarda hasta tres, recorridas a los primeros lugares y sin repetirse' do
      shirt = article(characteristic2_id: size.id, characteristic3_id: size.id)
      expect([shirt.characteristic1_id, shirt.characteristic2_id, shirt.characteristic3_id]).to eq([size.id, nil, nil])
      expect(color.catalog_items).to be_empty
      expect(size.catalog_items).to eq([shirt])
      expect(size.articles_count).to eq(1)
    end

    it 'solo en almacenables que no son kit, y si las usa pide al menos una' do
      expect(article(characteristic1_id: color.id, is_stockable: false)).to have_attributes(uses_characteristics: false,
                                                                                            characteristic1_id: nil)
      expect(article(name: 'Kit', characteristic1_id: color.id, is_kit: true).characteristic1_id).to be_nil
      expect(account.catalog_items.build(name: 'Gorra', uses_characteristics: true)).not_to be_valid
      expect(account.catalog_items.build(name: 'Gorra', characteristic1_id: color.id).characteristic1_id).to eq(color.id)
      expect(account.catalog_items.create!(name: 'Gorra', characteristic1_id: color.id).characteristic1_id).to be_nil
    end

    it 'no acepta características de otra cuenta' do
      foreign = create(:account).crm_characteristics.create!(name: 'Color')
      expect(account.catalog_items.build(name: 'Gorra', uses_characteristics: true, characteristic1_id: foreign.id)).not_to be_valid
    end

    it 'no se cambian si el artículo ya está en cotizaciones' do
      shirt = article(characteristic1_id: color.id)
      allow(QuoteItem).to receive(:exists?).with(catalog_item_id: shirt.id).and_return(true)
      expect(shirt.update(characteristic2_id: size.id)).to be(false)
      expect(shirt.errors.full_messages.join).to include('ya está en cotizaciones')
      expect(shirt.reload.update(notes: 'otra nota')).to be(true)
    end
  end
end
