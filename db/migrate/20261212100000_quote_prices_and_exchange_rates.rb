# Cotizaciones (2026-12-08):
#   catalog_items.variable_price    «Precio variable»: sin «Cambiar precios» (Roles) solo se cambia el precio de estos
#                                   productos en la cotización (Quotes::PriceGuard). Los existentes quedan fijos.
#   quotes.exchange_rates           { 'USD' => 17.5 } tipo de cambio de la cotización (sale de Monedas; se ajusta con
#                                   «Cambiar precios»; Quotes::Exchange)
#   quote_items.source_currency     la moneda del precio del catálogo (o de su lista)
#   quote_items.source_unit_price   ese precio sin convertir (nota y reconversión)
class QuotePricesAndExchangeRates < ActiveRecord::Migration[7.0]
  def change
    add_column :catalog_items, :variable_price, :boolean, default: false, null: false
    add_column :quotes, :exchange_rates, :jsonb, default: {}, null: false
    add_column :quote_items, :source_currency, :string, limit: 3
    add_column :quote_items, :source_unit_price, :decimal, precision: 14, scale: 2
  end
end
