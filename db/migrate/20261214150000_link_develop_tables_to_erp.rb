# CrmZeus S0 corregido (regla del equipo 2026-12-04: se usan las tablas de develop, no las crm_*):
# - Liga con el ERP (`erp_id` = id del ERP como texto, `erp_synced_at`) en `organizations` (CIDCLIENTEPROVEEDOR) y
#   `catalog_items` (CIDPRODUCTO), como ya la traen las crm_* (20261209100300). La liga vive en Wintook.
# - Características del artículo (K0.3: USAR_CARACTERISTICAS + CARACTERISTICA_ID1..3) pasan a `catalog_items`.
# - Vendedor del ERP ↔ usuario de la cuenta: `account_users.erp_seller_id` (CIDAGENTE). master2 solo sincroniza agentes
#   de venta (CTIPOAGENTE 1, 2) y liga el cliente por CIDAGENTEVENTA: una persona = un agente, sin cobradores.
class LinkDevelopTablesToErp < ActiveRecord::Migration[7.0]
  def change
    %i[organizations catalog_items].each do |table|
      change_table table, bulk: true do |t|
        t.string :erp_id
        t.datetime :erp_synced_at
      end
      add_index table, [:account_id, :erp_id], unique: true, where: 'erp_id IS NOT NULL', name: "index_#{table}_on_erp_id"
    end

    change_table :catalog_items, bulk: true do |t|
      t.boolean :uses_characteristics, null: false, default: false
      (1..3).each do |n|
        t.references :"characteristic#{n}", foreign_key: { to_table: :crm_characteristics, on_delete: :nullify }, index: true
      end
    end

    add_column :account_users, :erp_seller_id, :string
    add_index :account_users, [:account_id, :erp_seller_id], unique: true, where: 'erp_seller_id IS NOT NULL',
                                                             name: 'index_account_users_on_erp_seller_id'
  end
end
