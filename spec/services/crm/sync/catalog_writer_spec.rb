# frozen_string_literal: true

require 'rails_helper'

# CrmZeus S1 — escritura de catálogos del ERP (master2 contpaq.js validate + save).
RSpec.describe Crm::Sync::CatalogWriter do
  let(:account) { create(:account) }
  let(:writer) { described_class.new(account) }

  before { Crm::DefaultCatalogs.ensure!(account) }

  it 'liga por nombre lo que ya existe (sin acentos ni mayúsculas) y crea lo que falta' do
    general = account.crm_warehouses.find_by!(name: 'Almacén general')
    writer.write('warehouses', 'erp_id' => '3', 'code' => 'GRAL', 'name' => 'ALMACEN GENERAL')
    expect(general.reload).to have_attributes(erp_id: '3', name: 'ALMACEN GENERAL', short_name: 'GRAL')
    expect(general.erp_synced_at).to be_present

    writer.write('warehouses', 'erp_id' => '7', 'code' => 'NTE', 'name' => 'Norte')
    expect(account.crm_warehouses.find_by!(erp_id: '7').name).to eq('Norte')
  end

  it 'el ERP pisa: la segunda vez actualiza por la liga, aunque cambie el nombre' do
    writer.write('customer_types', 'erp_id' => '14', 'name' => 'Usuario final')
    writer.write('customer_types', 'erp_id' => '14', 'name' => 'Usuario final (cambiado)')
    expect(account.crm_lookups.customer_type.where(erp_id: '14').pluck(:name)).to eq(['Usuario final (cambiado)'])
  end

  it 'la moneda se empata por la clave del SAT: «Moneda nacional» es el peso de Wintook' do
    peso = account.crm_currencies.find_by!(iso_code: 'MXN')
    writer.write('currencies', 'erp_id' => '1', 'name' => 'Moneda nacional', 'symbol' => '$', 'amount_in_words' => 'Pesos/M.N.',
                               'iso_code' => 'MXN')
    expect(peso.reload).to have_attributes(erp_id: '1', name: 'Moneda nacional', amount_in_words: 'PESOS/M.N.', is_local: true)
  end

  it 'no liga un nombre que ya tiene otro registro ligado a otro id del ERP' do
    writer.write('ratings', 'erp_id' => '20', 'name' => 'Cliente Oro')
    expect { writer.write('ratings', 'erp_id' => '21', 'name' => 'cliente oro') }
      .to raise_error(Crm::Sync::Error, /ya está ligado a otro registro del ERP \(id 20\)/)
  end

  it 'los valores van con su característica, al final, y avisan si se repiten en ella' do
    writer.write('characteristics', 'erp_id' => '6', 'name' => 'TAPIZ')
    expect { writer.write('characteristic_values', 'erp_id' => '1', 'characteristic_erp_id' => '99', 'name' => 'X') }
      .to raise_error(Crm::Sync::Error, /no está sincronizada/)

    writer.write('characteristic_values', 'erp_id' => '21', 'characteristic_erp_id' => '6', 'name' => 'Oxen Spurce', 'code' => 'OSP')
    writer.write('characteristic_values', 'erp_id' => '22', 'characteristic_erp_id' => '6', 'name' => 'Laredo', 'code' => 'LBU')
    tapiz = account.crm_characteristics.find_by!(erp_id: '6')
    expect(tapiz.values.map { |value| [value.name, value.position] }).to eq([['Oxen Spurce', 0], ['Laredo', 1]])

    expect { writer.write('characteristic_values', 'erp_id' => '29', 'characteristic_erp_id' => '6', 'name' => 'Oxen Spurce') }
      .to raise_error(Crm::Sync::Error, /en «TAPIZ» ya está ligado .* \(id 21\)/)
    expect { writer.write('characteristic_values', 'erp_id' => '30', 'characteristic_erp_id' => '6', 'name' => 'Otro', 'code' => 'osp') }
      .to raise_error(Crm::Sync::Error, /mismo nombre o clave en «TAPIZ»/)
  end

  it 'recorta al largo de la columna y rechaza secciones desconocidas o renglones sin id' do
    writer.write('characteristics', 'erp_id' => '1', 'name' => 'X' * 80)
    expect(account.crm_characteristics.find_by!(erp_id: '1').name.size).to eq(60)
    expect { writer.write('articles', 'erp_id' => '1', 'name' => 'X') }.to raise_error(Crm::Sync::Error)
    expect { writer.write('sellers', 'erp_id' => '1', 'name' => 'Laura') }.to raise_error(Crm::Sync::Error, /Sección desconocida/)
    expect { writer.write('warehouses', 'name' => 'Sin id') }.to raise_error(Crm::Sync::Error, /id del ERP/)
  end
end
