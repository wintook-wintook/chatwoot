# Agente de soporte · F9 (docs/agente_soporte_plan.md): el chat del Centro de ayuda de Dali también revisa «algo no me
# funciona». La plática recuerda de qué empresa se habla, la revisión en curso y el problema mientras elige la empresa;
# cada respuesta puede traer botones (choices) y se marca si fue de soporte (no se reintenta con artículos).
class AddSupportToPortalChats < ActiveRecord::Migration[7.0]
  def change
    change_table :portal_chats, bulk: true do |t|
      t.references :support_account, foreign_key: { to_table: :accounts, on_delete: :nullify }, index: false
      t.references :support_session, foreign_key: { on_delete: :nullify }, index: false
      t.text :support_problem
    end
    change_table :portal_chat_messages, bulk: true do |t|
      t.jsonb :choices, null: false, default: []
      t.boolean :support, null: false, default: false
    end
  end
end
