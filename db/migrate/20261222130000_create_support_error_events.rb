# Agente de soporte · capa ③ (docs/agente_soporte_plan.md F1, D9): lo que le salió en pantalla a cada usuario.
# Errores de la API del panel (sin el cuerpo de lo que se envió), 14 días. El mismo error repetido en pocos minutos
# suma en `occurrences` en lugar de otra fila.
class CreateSupportErrorEvents < ActiveRecord::Migration[7.0]
  def change
    create_table :support_error_events do |t|
      t.references :account, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :user, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.string :http_method, null: false
      t.string :resource, null: false
      t.string :action, null: false
      t.integer :status, null: false
      t.string :reason, null: false
      t.string :message
      t.jsonb :fields, null: false, default: []
      t.string :screen
      t.bigint :record_id
      t.integer :occurrences, null: false, default: 1
      t.datetime :last_at, null: false
      t.timestamps
    end
    add_index :support_error_events, [:account_id, :user_id, :last_at], name: 'index_support_error_events_by_person'
    add_index :support_error_events, :last_at
  end
end
