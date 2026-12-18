# frozen_string_literal: true

require 'rails_helper'

# Tablero de control (BI0) — el costo del catálogo en cada partida al cotizar, para la utilidad.
RSpec.describe QuoteItem do
  let(:account) { create(:account) }
  let(:contact) { create(:contact, account: account) }
  let(:quote) { account.quotes.create!(contact: contact) }

  it 'toma el costo del producto al ligarlo y lo convierte con el tipo de cambio de su precio' do
    item = account.catalog_items.create!(name: 'Bomba', price: 100, cost: 60, currency: 'USD')
    line = quote.items.create!(account: account, description: 'Bomba', catalog_item: item, unit_price: 2000, source_unit_price: 100,
                               source_currency: 'USD')
    expect(line.unit_cost.to_f).to eq(1200.0)

    loose = quote.items.create!(account: account, description: 'Mano de obra', unit_price: 500)
    expect(loose.unit_cost).to be_nil
  end
end
