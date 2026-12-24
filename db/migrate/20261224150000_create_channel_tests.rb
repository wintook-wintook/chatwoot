# Soporte eficiente · Test del canal (docs/soporte_eficiente_plan.md): una prueba de ida y vuelta de una bandeja, pedida en el
# chat de Dali. La tarjeta vive en la respuesta (portal_chat_messages.channel_test_id).
class CreateChannelTests < ActiveRecord::Migration[7.0]
  def change
    create_table :channel_tests do |t|
      t.references :account, null: false, foreign_key: { on_delete: :cascade }
      t.references :inbox, null: false, foreign_key: { on_delete: :cascade }
      t.references :user, null: false, foreign_key: { on_delete: :cascade }
      t.string :code, null: false
      t.string :mode, null: false
      t.string :status, null: false, default: 'ready'
      t.string :send_status, null: false, default: 'pending'
      t.string :receive_status, null: false, default: 'pending'
      t.text :send_error
      t.bigint :conversation_id
      t.bigint :outbound_message_id, index: true
      t.bigint :inbound_message_id
      t.datetime :started_at
      t.datetime :sent_at
      t.datetime :finished_at
      t.timestamps
    end
    add_reference :portal_chat_messages, :channel_test, foreign_key: { on_delete: :nullify }, index: true
  end
end
