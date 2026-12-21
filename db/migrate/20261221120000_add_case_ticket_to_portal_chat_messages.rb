# Centro de ayuda · caso al acabarse los intentos del chat (docs/centro_ayuda_casos_plan.md F1):
# la primera respuesta de la cadena guarda el caso que se levantó, para no levantar otro por la misma pregunta.
class AddCaseTicketToPortalChatMessages < ActiveRecord::Migration[7.0]
  def change
    add_reference :portal_chat_messages, :case_ticket, foreign_key: { on_delete: :nullify }, index: true
  end
end
