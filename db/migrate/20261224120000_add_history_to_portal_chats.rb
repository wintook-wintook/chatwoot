# Soporte eficiente · E2 (docs/soporte_eficiente_plan.md §3 bis): el historial de pláticas del chat del Centro de ayuda.
# title: su primera pregunta (se puede cambiar) · last_message_at: para ordenarlas · hidden_at: «quitar de mi historial».
class AddHistoryToPortalChats < ActiveRecord::Migration[7.0]
  def up
    change_table :portal_chats, bulk: true do |t|
      t.string :title
      t.datetime :last_message_at
      t.datetime :hidden_at
    end
    execute <<~SQL.squish
      UPDATE portal_chats c SET
        last_message_at = (SELECT MAX(m.created_at) FROM portal_chat_messages m WHERE m.portal_chat_id = c.id),
        title = (SELECT LEFT(REGEXP_REPLACE(TRIM(m.content), '\\s+', ' ', 'g'), 80) FROM portal_chat_messages m
                 WHERE m.portal_chat_id = c.id AND m.role = 'user' ORDER BY m.id LIMIT 1)
    SQL
  end

  def down
    change_table(:portal_chats, bulk: true) { |t| t.remove :title, :last_message_at, :hidden_at }
  end
end
