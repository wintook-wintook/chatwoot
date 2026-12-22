# Agente de soporte · F19 (docs/agente_soporte_plan.md §10.2, D16e): bitácora de cada arreglo que se hizo con el botón
# «Arreglar» de Dali: quién, en qué cuenta, qué arreglo, el antes y el después (para deshacer, F21) y desde dónde.
class CreateSupportFixLogs < ActiveRecord::Migration[7.0]
  def change
    create_table :support_fix_logs do |t|
      t.bigint :account_id, null: false
      t.bigint :user_id
      t.bigint :support_session_id
      t.string :fix_key, null: false
      t.string :finding_code
      t.jsonb :params, null: false, default: {}
      t.jsonb :before, null: false, default: {}
      t.jsonb :after, null: false, default: {}
      t.string :source, null: false, default: 'panel'
      t.datetime :undone_at
      t.timestamps
    end
    add_index :support_fix_logs, [:account_id, :created_at]
    add_index :support_fix_logs, :support_session_id
  end
end
