# CrmZeus K0.3 — características (master2 `apiCrm/characteristics`: CARACTERISTICAS + CARACTERISTICAS_VALORES) y su
# uso en el artículo (ARTICULOS_DETALLES: USAR_CARACTERISTICAS + CARACTERISTICA_ID1..3).
# Decisión 2026-12-01 (master2 no lo hace en el ABC): los valores guardan el orden capturado (`position`) y su clave no
# se repite dentro de la característica. `erp_id`/`erp_synced_at` = liga con el ERP (sincronización).
class CreateCrmCharacteristics < ActiveRecord::Migration[7.0]
  def change
    create_characteristics
    create_values
    change_table :crm_articles, bulk: true do |t|
      t.boolean :uses_characteristics, null: false, default: false
      (1..3).each do |n|
        t.references :"characteristic#{n}", foreign_key: { to_table: :crm_characteristics }, index: true
      end
    end
  end

  private

  def create_characteristics
    create_table :crm_characteristics do |t|
      t.references :account, null: false, foreign_key: true, index: false
      t.string :name, limit: 60, null: false
      t.string :erp_id
      t.datetime :erp_synced_at
      t.timestamps
    end
    add_index :crm_characteristics, 'account_id, lower((name)::text)', unique: true,
                                                                       name: 'index_crm_characteristics_unique_name'
    add_index :crm_characteristics, [:account_id, :erp_id], unique: true, where: 'erp_id IS NOT NULL',
                                                            name: 'index_crm_characteristics_on_erp_id'
  end

  def create_values
    create_table :crm_characteristic_values do |t|
      t.references :characteristic, null: false, foreign_key: { to_table: :crm_characteristics, on_delete: :cascade },
                                    index: false
      t.string :name, limit: 20, null: false
      t.string :code, limit: 3
      t.integer :position, null: false, default: 0
      t.string :erp_id
      t.datetime :erp_synced_at
      t.timestamps
    end
    add_index :crm_characteristic_values, 'characteristic_id, lower((name)::text)', unique: true,
                                                                                    name: 'index_crm_characteristic_values_unique_name'
    add_index :crm_characteristic_values, [:characteristic_id, :erp_id], unique: true, where: 'erp_id IS NOT NULL',
                                                                         name: 'index_crm_characteristic_values_on_erp_id'
    add_index :crm_characteristic_values, 'characteristic_id, lower((code)::text)', unique: true, where: 'code IS NOT NULL',
                                                                                    name: 'index_crm_characteristic_values_unique_code'
  end
end
