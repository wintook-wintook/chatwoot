# Soporte eficiente · F1 (docs/soporte_eficiente_plan.md §3): de qué empresa era cada mensaje del chat del Centro de ayuda.
# Hasta hoy una plática era de una sola empresa: a los mensajes que ya existen les toca la de su plática.
class AddSupportAccountToPortalChatMessages < ActiveRecord::Migration[7.0]
  def up
    add_reference :portal_chat_messages, :support_account, foreign_key: { to_table: :accounts, on_delete: :nullify }, index: false
    execute <<~SQL.squish
      UPDATE portal_chat_messages m SET support_account_id = c.support_account_id
      FROM portal_chats c WHERE c.id = m.portal_chat_id AND c.support_account_id IS NOT NULL
    SQL
  end

  def down
    remove_reference :portal_chat_messages, :support_account, foreign_key: { to_table: :accounts }
  end
end
