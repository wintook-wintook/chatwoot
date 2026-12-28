# Dali Soporte por canales · C1 (docs/dali_soporte_canales_plan.md §3): qué usuario del sistema escribe desde un canal. Va en el
# contacto DE ESE CANAL (contact_inbox): al unir contactos, el otro no hereda el acceso.
class CreateSupportChannelLinks < ActiveRecord::Migration[7.0]
  def change
    create_table :support_channel_links do |t|
      t.references :contact_inbox, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :user, null: false, foreign_key: { on_delete: :cascade }
      t.string :source_id, null: false
      t.datetime :last_used_at, null: false
      t.datetime :revoked_at
      t.timestamps
    end
    add_index :support_channel_links, :contact_inbox_id, unique: true, where: 'revoked_at IS NULL', name: 'index_support_channel_links_current'
  end
end
