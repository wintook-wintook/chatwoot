# Precio variable (2026-12-08): en la cotización, quien no tiene «Cambiar precios» (Roles) solo puede cambiar el precio
# de los productos con precio variable. Los que ya existen quedan sin marcar (precio fijo).
class AddVariablePriceToCatalogItems < ActiveRecord::Migration[7.0]
  def change
    add_column :catalog_items, :variable_price, :boolean, default: false, null: false
  end
end
