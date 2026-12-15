# frozen_string_literal: true

require 'rails_helper'

# Dali — cotizaciones: buscar en el catálogo, proponer (tarjeta) y crear/mandar al confirmar.
RSpec.describe Assistant::QuoteTools do
  let(:account) { create(:account) }
  let(:user) { create(:user, account: account, role: :administrator) }
  let(:admin) { Access::Grant.new(nil, nil) }
  let(:contact) { create(:contact, account: account, name: 'Mario Pérez') }
  let(:tools) { Assistant::Tools.new(account: account, user: user, grant: admin, zone: Time.zone) }
  let(:executor) { Assistant::Executor.new(account: account, user: user, grant: admin, zone: Time.zone) }
  let!(:service) { account.catalog_items.create!(name: 'Mantenimiento de minisplit', kind: :service, price: 1200, unit: 'servicio') }

  before { CaseSetting.for_account(account).update!(default_tax_percent: 16) }

  def propose(items, **extra)
    tools.call('propose_create_quote', { 'contact_id' => contact.id, 'items' => items }.merge(extra.stringify_keys))
  end

  it 'busca en el catálogo con su precio' do
    found = tools.call('search_catalog', { 'query' => 'minisplit' })[:result]
    expect(found[:items].first).to include(id: service.id, price: 1200.0, unit: 'servicio')
  end

  it 'propone con el precio del catálogo y una partida libre, con totales e IVA de la empresa' do
    result = propose([{ 'catalog_item_id' => service.id, 'quantity' => 3 },
                      { 'description' => 'Capacitor 35 µF', 'quantity' => 1, 'unit_price' => 180 }])
    labels = result[:proposal]['labels']
    expect(labels['items'].pluck('unit_price')).to eq([1200.0, 180.0])
    expect(labels['totals']).to eq('net' => 3780.0, 'tax' => 604.8, 'withheld' => 0.0, 'total' => 4384.8)
    expect(labels['rows']).to include(['CLIENT', 'Mario Pérez'])
  end

  it 'no propone una partida libre sin precio: pide preguntarlo' do
    result = propose([{ 'description' => 'Instalación especial', 'quantity' => 1 }])
    expect(result[:result][:error]).to include('Falta el precio')
    expect(result[:proposal]).to be_nil
  end

  it 'al confirmar crea la cotización en borrador con sus partidas y la manda por su conversación' do
    proposal = propose([{ 'catalog_item_id' => service.id, 'quantity' => 2 }])[:proposal]
    payload = proposal['payload'].merge('items' => [{ 'catalog_item_id' => service.id, 'quantity' => 2, 'unit_price' => 1000 }])

    result = executor.call('create_quote', payload)
    quote = account.quotes.last
    expect(result['label']).to include(quote.folio)
    expect(quote).to have_attributes(status: 'draft', contact_id: contact.id, assignee_id: user.id)
    expect(quote.items.sole).to have_attributes(catalog_item_id: service.id, unit_price: 1000, tax_percent: 16)
    expect(quote.net_total).to eq(2000)

    expect { executor.call('send_quote', { 'quote_id' => quote.id }) }
      .to raise_error(Assistant::Executor::Refused)
    create(:conversation, account: account, contact: contact)
    executor.call('send_quote', { 'quote_id' => quote.id })
    expect(quote.reload.status).to eq('sent')
  end

  it 'sin permiso de escribir en Ventas no propone' do
    grant = instance_double(Access::Grant, writable?: false, contacts: account.contacts, case_tickets: account.case_tickets)
    limited = Assistant::Tools.new(account: account, user: user, grant: grant, zone: Time.zone)
    result = limited.call('propose_create_quote', { 'contact_id' => contact.id, 'items' => [{ 'quantity' => 1 }] })
    expect(result[:result][:error]).to include('permiso')
  end

  it 'la palabra en el nombre pesa más que en la descripción: no pregunta entre dos que no empatan' do
    account.catalog_items.create!(name: 'Facial hidratante', kind: :service, price: 700, description: 'Limpieza e hidratación profunda')
    deep = account.catalog_items.create!(name: 'Limpieza facial profunda', kind: :service, price: 850)
    found = tools.call('search_catalog', { 'query' => 'limpieza facial profunda' })[:result]
    expect(found[:items].first[:id]).to eq(deep.id)
    expect(found[:note]).to be_nil
  end

  it 'lista las cotizaciones del cliente' do
    executor.call('create_quote', propose([{ 'catalog_item_id' => service.id, 'quantity' => 1 }])[:proposal]['payload'])
    listed = tools.call('list_quotes', { 'contact_id' => contact.id })[:result][:quotes]
    expect(listed.first).to include(contact: 'Mario Pérez', status: 'draft', net_total: 1200.0)
  end

  context 'with precios del Catálogo que ya incluyen el IVA' do
    let(:iva16) { account.tax_rates.create!(name: 'IVA 16%', percent: 16) }
    let!(:dama) { account.catalog_items.create!(name: 'Corte de dama', kind: :service, price: 350, price_includes_tax: true, tax_rate: iva16) }

    before do
      account.catalog_items.create!(name: 'Corte de caballero', kind: :service, price: 200, price_includes_tax: true, tax_rate: iva16)
    end

    it 'busca con el precio sin IVA y avisa que pregunte cuál si varias encajan igual' do
      found = tools.call('search_catalog', { 'query' => 'cortes' })[:result]
      expect(found[:items].map { |i| i.slice(:name, :price, :price_with_tax) })
        .to contain_exactly({ name: 'Corte de caballero', price: 172.41, price_with_tax: 200.0 },
                            { name: 'Corte de dama', price: 301.72, price_with_tax: 350.0 })
      expect(found[:note]).to include('pregúntale cuál')
      expect(tools.call('search_catalog', { 'query' => 'corte dama' })[:result][:note]).to be_nil
    end

    it 'no suma el IVA dos veces si el modelo manda el precio de lista, y la tarjeta da el total exacto' do
      labels = propose([{ 'catalog_item_id' => dama.id, 'quantity' => 2, 'unit_price' => 350 }])[:proposal]['labels']
      expect(labels['items'].first['unit_price']).to eq(301.72)
      expect(labels['totals']).to include('net' => 603.44, 'tax' => 96.56, 'total' => 700.0)
    end

    it 'toma el producto por su nombre aunque el modelo no mande su id' do
      labels = propose([{ 'description' => 'corte de dama', 'quantity' => 1, 'unit_price' => 350 }])[:proposal]['labels']
      expect(labels['items'].first).to include('catalog_item_id' => dama.id, 'unit_price' => 301.72)
    end
  end

  describe 'el cliente lo dice el usuario' do
    let!(:jane) { create(:contact, account: account, name: 'Jane Roe') }

    it 'no propone para un cliente que nadie dijo; sí para el que nombró o el que está viendo' do
      item = [{ 'catalog_item_id' => service.id, 'quantity' => 1 }]
      tools.turn = { question: 'cotiza un mantenimiento', said: 'cotiza un mantenimiento' }
      blocked = tools.call('propose_create_quote', { 'contact_id' => jane.id, 'items' => item })
      expect(blocked[:result][:error]).to include('con qué cliente')

      tools.turn = { question: 'para mario', said: 'cotiza un mantenimiento para mario' }
      expect(propose(item)[:proposal]).to be_present

      tools.turn = { question: 'cotízale esto', said: 'cotízale esto', context: { 'contact_id' => jane.id } }
      expect(tools.call('propose_create_quote', { 'contact_id' => jane.id, 'items' => item })[:proposal]).to be_present
    end
  end
end
