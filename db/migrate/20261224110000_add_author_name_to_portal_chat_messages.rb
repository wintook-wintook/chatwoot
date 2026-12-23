# Soporte eficiente · E1 (docs/soporte_eficiente_plan.md §3 bis): quién escribió cada mensaje del chat del Centro de ayuda.
# Se guarda en el mensaje: cambiar el nombre de quien contesta no reescribe las pláticas viejas.
class AddAuthorNameToPortalChatMessages < ActiveRecord::Migration[7.0]
  def up
    add_column :portal_chat_messages, :author_name, :string
    execute <<~SQL.squish
      UPDATE portal_chat_messages m SET author_name = CASE WHEN m.role = 'user' THEN c.author_name ELSE 'Dali Soporte' END
      FROM portal_chats c WHERE c.id = m.portal_chat_id
    SQL
  end

  def down
    remove_column :portal_chat_messages, :author_name
  end
end
