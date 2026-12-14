# frozen_string_literal: true

require 'rails_helper'

# CrmZeus S2 — artículos del ERP → catalog_items (master2 contpaq.js validate + save 'articulos').
RSpec.describe Crm::Sync::ArticleWriter do
  let(:account) { create(:account) }
  let(:writer) { described_class.new(account) }
  let(:items) { account.catalog_items }
  let(:list) { CatalogPriceLists.default_for(account) }
  let!(:usd) { CatalogCurrencies.for_code(account, 'USD').tap { |currency| currency.update!(erp_id: '2') } }
  let!(:minimum) { account.crm_lookups.create!(kind: :price_list, name: 'Precio mínimo', erp_id: '2') }

  before do
    CatalogParameters.ensure!(account)
    list.update!(erp_id: '1')
    CatalogCurrencies.for_code(account, 'MXN').update!(erp_id: '1')
  end

  def row(attributes = {})
    { 'erp_id' => '10', 'code' => 'MAC501', 'name' => 'Mouse', 'stockable' => true, 'kit' => false, 'weight' => 1.5, 'unit' => 'PIEZA',
      'prices' => [price('1', 200), price('2', 100)], 'taxes' => [16.0], 'withholdings' => [], 'characteristics' => [],
      'components' => [] }.merge(attributes.stringify_keys)
  end

  def price(list_id, amount, currency = '1')
    { 'erp_id' => list_id, 'name' => "Lista #{list_id}", 'price' => amount, 'currency_erp_id' => currency }
  end

  def item(erp_id = '10') = items.find_by!(erp_id: erp_id)

  it 'crea el producto con su unidad, precios e impuestos, y la segunda vez lo actualiza' do
    expect(writer.write(row(unit: 'Pulgada', unit_sat_code: 'inh', currency_erp_id: '2'))).to eq([])
    expect(item).to have_attributes(sku: 'MAC501', name: 'Mouse', price: 200, currency: 'USD', unit_weight: 1.5, catalog_status: 'catalogued')
    expect(item.catalog_unit.sat_code).to eq('INH')
    expect(item.list_prices.to_h { |entry| [entry.price_list_id, [entry.price.to_i, entry.currency]] })
      .to eq(list.id => [200, 'USD'], minimum.id => [100, 'USD'])

    writer.write(row(name: 'Mouse 2', prices: [price('1', 250)]))
    expect(items.count).to eq(1)
    expect(item).to have_attributes(name: 'Mouse 2', price: 250, currency: 'MXN')
    expect(item.list_prices.pluck(:price_list_id)).to eq([list.id])
  end

  it 'liga por la clave y no toca lo que el ERP no tiene' do
    own = account.crm_lookups.create!(kind: :price_list, name: 'Mayoreo')
    mouse = items.create!(name: 'Ratón', sku: 'mac501', price: 1, cost: 50, category: 'Cómputo', description: 'Inalámbrico')
    mouse.list_prices.create!(price_list: own, price: 80)
    writer.write(row(description: ''))
    expect(mouse.reload).to have_attributes(erp_id: '10', name: 'Mouse', price: 200, cost: 50, category: 'Cómputo', description: 'Inalámbrico')
    expect(mouse.list_prices.find_by!(price_list: own).price).to eq(80)
  end

  it 'si la lista predeterminada no es del ERP, conserva el precio y la moneda' do
    list.update!(erp_id: nil)
    mouse = items.create!(name: 'Mouse', price: 99)
    writer.write(row(prices: [price('2', 100)], currency_erp_id: '2'))
    expect(mouse.reload).to have_attributes(erp_id: '10', price: 99, currency: 'MXN')
  end

  it 'no toma la clave de otro artículo del ERP ni la de un producto no catalogado' do
    writer.write(row)
    expect { writer.write(row(erp_id: '11', name: 'Otro')) }.to raise_error(Crm::Sync::Error, /ya está ligada .* \(id 10\)/)
    items.create!(name: 'Borrador', sku: 'B1', price: 1, catalog_status: :uncatalogued)
    expect { writer.write(row(erp_id: '12', code: 'B1', name: 'B')) }.to raise_error(Crm::Sync::Error, /no catalogado/)
  end

  it 'el nombre repetido lleva su clave y avisa' do
    writer.write(row)
    2.times do
      expect(writer.write(row(erp_id: '11', code: 'MAC502', name: 'MOUSE'))).to contain_exactly(/quedó como «MOUSE \(MAC502\)»/)
    end
    expect(item('11').name).to eq('MOUSE (MAC502)')
    expect(item.name).to eq('Mouse')
  end

  it 'sin impuestos lleva IVA 16 %; los demás se buscan por porcentaje o se crean' do
    writer.write(row(taxes: []))
    expect(item.tax_rate.name).to eq('IVA 16 %')
    writer.write(row(taxes: [16.0, 18.0], withholdings: [10.67]))
    expect(item.extra_tax_rates.map(&:name)).to eq(['IVA 18 %'])
    expect(item.withholding_rates.map(&:name)).to eq(['Ret. IVA 10.67 %'])
    expect { writer.write(row(taxes: [16.0, 16.0])) }.to raise_error(Crm::Sync::Error, /2 impuestos iguales/)
  end

  it 'exento: lleva «Exento» en lugar del IVA 16 % y conserva los adicionales' do
    writer.write(row(exempt: true, taxes: []))
    expect(item.tax_rate).to have_attributes(exempt: true, percent: 0)
    writer.write(row(exempt: true, taxes: [8.0]))
    expect(item.tax_rate.exempt).to be(true)
    expect(item.extra_tax_rates.map { |rate| rate.percent.to_i }).to eq([8])
  end

  it 'reactiva lo que la sincronización dio de baja, pero respeta la baja hecha a mano' do
    writer.write(row)
    Crm::Sync::ArticleRetirement.new(account).write('erp_id' => '10')
    expect(writer.write(row)).to contain_exactly(/reactivado/)
    expect(item).to have_attributes(status: 'active', active: true, suspension_reason: nil)

    item.update!(status: :inactive, suspension_reason: 'Descontinuado')
    expect(writer.write(row)).to eq([])
    expect(item.status).to eq('inactive')
  end

  it 'características: las sincronizadas; con cotizaciones no cambian y avisa' do
    color = account.crm_characteristics.create!(name: 'COLOR', erp_id: '2')
    colored = row(characteristics: [{ 'erp_id' => '2', 'name' => 'COLOR' }])
    writer.write(colored)
    expect(item).to have_attributes(uses_characteristics: true, characteristic1_id: color.id)
    expect { writer.write(row(characteristics: [{ 'erp_id' => '9', 'name' => 'TALLA' }])) }.to raise_error(Crm::Sync::Error, /«TALLA» no ha sido/)

    allow(QuoteItem).to receive(:exists?).and_return(true)
    expect(writer.write(colored)).to eq([])
    expect(writer.write(row(name: 'Mouse 3'))).to contain_exactly(/ya está en cotizaciones/)
    expect(item).to have_attributes(name: 'Mouse 3', uses_characteristics: true)
  end

  it 'kit: pide sus componentes sincronizados, suma los repetidos y, si falla, no deja nada' do
    parts = [{ 'erp_id' => '10', 'name' => 'Mouse', 'quantity' => 2 }, { 'erp_id' => '10', 'name' => 'Mouse', 'quantity' => 3 }]
    kit = row(erp_id: '20', code: 'KIT', name: 'Kit', stockable: false, kit: true, components: parts)
    expect { writer.write(kit) }.to raise_error(Crm::Sync::Error, /«10 - Mouse» no ha sido sincronizado/)
    expect(items.count).to eq(0)

    writer.write(row)
    writer.write(kit)
    part = item('20').kit_components.sole
    expect(part).to have_attributes(component_id: item.id, quantity: 5)
    part.update!(replaceable: true)
    writer.write(kit)
    expect(item('20').kit_components.sole.replaceable).to be(true)
    expect { writer.write(kit.merge('components' => [])) }.to raise_error(Crm::Sync::Error, /No se encontraron componentes/)
  end

  it 'rechaza lo que no se ha sincronizado o viene incompleto' do
    expect { writer.write(row(prices: [price('5', 1)])) }.to raise_error(Crm::Sync::Error, /«Lista 5» no ha sido sincronizada/)
    usd.update!(erp_id: nil)
    expect { writer.write(row(currency_erp_id: '2', currency: 'Dólar')) }.to raise_error(Crm::Sync::Error, /Dólar no ha sido/)
    expect { writer.write(row(code: '')) }.to raise_error(Crm::Sync::Error, /clave/)
    expect(items.count).to eq(0)
  end
end
