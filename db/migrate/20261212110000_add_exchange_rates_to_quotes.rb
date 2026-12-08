# Tipo de cambio en la cotización (2026-12-08): el producto en otra moneda se convierte al agregarlo.
#   quotes.exchange_rates           { 'USD' => 17.5 } cuántos de la moneda local vale cada moneda extranjera (sale del
#                                   catálogo de Monedas y se puede ajustar en la cotización con «Cambiar precios»)
#   quote_items.source_currency     la moneda del precio del catálogo (o de su lista)
#   quote_items.source_unit_price   ese precio, sin convertir (para la nota y para volver a convertir)
class AddExchangeRatesToQuotes < ActiveRecord::Migration[7.0]
  def change
    add_column :quotes, :exchange_rates, :jsonb, default: {}, null: false
    add_column :quote_items, :source_currency, :string, limit: 3
    add_column :quote_items, :source_unit_price, :decimal, precision: 14, scale: 2
  end
end
