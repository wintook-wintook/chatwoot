# Soporte eficiente · E3 (docs/soporte_eficiente_plan.md §3 bis): la revisión de su cuenta de la que salió cada respuesta, para
# que el equipo la vea en la plática. (portal_chats.support_session_id es solo la que está en curso.)
class AddSupportSessionToPortalChatMessages < ActiveRecord::Migration[7.0]
  def change
    add_reference :portal_chat_messages, :support_session, foreign_key: { on_delete: :nullify }, index: true
  end
end
