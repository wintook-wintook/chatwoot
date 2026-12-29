# Soporte: configuración o código · G0 (docs/soporte_configuracion_o_codigo_plan.md §4): los errores internos con su línea.
# Sin FK en conversación, mensaje y agente: el error se guarda por la cola y pudieron borrarse antes.
class CreateSupportInternalErrors < ActiveRecord::Migration[7.0]
  def change # rubocop:disable Metrics/MethodLength
    create_table :support_internal_errors do |t| # rubocop:disable Rails/CreateTableWithTimestamps
      t.string :fingerprint, null: false, index: { unique: true }
      t.references :account, foreign_key: { on_delete: :cascade }, index: false
      t.bigint :conversation_id
      t.bigint :message_id
      t.bigint :tracking_template_id
      t.string :source, null: false
      t.string :level, null: false, default: 'error'
      t.string :place
      t.string :error_class, null: false
      t.string :message
      t.jsonb :frames, null: false, default: []
      t.string :app_version
      t.integer :occurrences, null: false, default: 1
      t.datetime :first_at, null: false
      t.datetime :last_at, null: false
    end
    add_index :support_internal_errors, [:account_id, :last_at]
    add_index :support_internal_errors, :conversation_id
    add_index :support_internal_errors, :last_at
  end
end
