# CrmZeus K0.1 — almacenes (ABC de master2 7aa2b335c, `apiCrm/stores`): nombre (50) y nombre abreviado (30),
# los dos obligatorios y sin repetirse; el principal (`ES_PPAL` → `is_default`) es exactamente uno, no se desmarca ni
# se borra, y es el que propone la cotización. `erp_id`/`erp_synced_at` = liga con el almacén del ERP (sincronización).
class CreateCrmWarehouses < ActiveRecord::Migration[7.0]
  def change
    create_table :crm_warehouses do |t|
      t.references :account, null: false, foreign_key: true, index: false
      t.string :name, limit: 50, null: false
      t.string :short_name, limit: 30, null: false
      t.boolean :is_default, null: false, default: false
      t.boolean :active, null: false, default: true
      t.string :erp_id
      t.datetime :erp_synced_at
      t.timestamps
    end
    add_index :crm_warehouses, 'account_id, lower((name)::text)', unique: true, name: 'index_crm_warehouses_unique_name'
    add_index :crm_warehouses, 'account_id, lower((short_name)::text)', unique: true,
                                                                        name: 'index_crm_warehouses_unique_short_name'
    add_index :crm_warehouses, :account_id, unique: true, where: 'is_default', name: 'index_crm_warehouses_one_main'
    add_index :crm_warehouses, [:account_id, :erp_id], unique: true, where: 'erp_id IS NOT NULL',
                                                       name: 'index_crm_warehouses_on_erp_id'
  end
end
