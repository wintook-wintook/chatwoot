# CrmZeus K0.2 — almacén en la cotización (master2: obligatorio en el encabezado, `quotations/form.js:861`) y en la
# partida (CONTPAQ, no en kits: `article.jade:115`). En la partida vacío = el del encabezado (`item.ALMACEN_ID ||
# quotation.ALMACEN_ID`, form.js:876). Las cuentas con cotizaciones y sin almacén reciben «Almacén general» como
# principal, y sus cotizaciones lo toman antes de volverlo obligatorio.
class AddWarehouseToCrmQuotes < ActiveRecord::Migration[7.0]
  class Warehouse < ApplicationRecord
    self.table_name = 'crm_warehouses'
  end

  class Quote < ApplicationRecord
    self.table_name = 'crm_quotes'
  end

  def up
    add_reference :crm_quotes, :warehouse, foreign_key: { to_table: :crm_warehouses }
    add_reference :crm_quote_items, :warehouse, foreign_key: { to_table: :crm_warehouses }

    Quote.distinct.pluck(:account_id).each do |account_id|
      main = Warehouse.find_by(account_id: account_id, is_default: true) ||
             Warehouse.create!(account_id: account_id, name: 'Almacén general', short_name: 'General', is_default: true)
      Quote.where(account_id: account_id, warehouse_id: nil).update_all(warehouse_id: main.id) # rubocop:disable Rails/SkipsModelValidations
    end

    change_column_null :crm_quotes, :warehouse_id, false
  end

  def down
    remove_reference :crm_quote_items, :warehouse, foreign_key: { to_table: :crm_warehouses }
    remove_reference :crm_quotes, :warehouse, foreign_key: { to_table: :crm_warehouses }
  end
end
