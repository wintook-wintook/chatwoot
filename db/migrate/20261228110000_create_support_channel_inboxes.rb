# Dali Soporte por canales · C2 (docs/dali_soporte_canales_plan.md): las bandejas donde contesta y de qué conversación sale cada plática.
class CreateSupportChannelInboxes < ActiveRecord::Migration[7.0]
  def change
    create_table :support_channel_inboxes do |t|
      t.references :inbox, null: false, foreign_key: { on_delete: :cascade }, index: { unique: true }
      t.boolean :active, null: false, default: false
      t.references :changed_by, foreign_key: { to_table: :users, on_delete: :nullify }, index: false
      t.datetime :changed_at
      t.timestamps
    end
    add_reference :portal_chats, :conversation, foreign_key: { on_delete: :nullify }, index: true
  end
end
