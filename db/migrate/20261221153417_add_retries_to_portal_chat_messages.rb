# Centro de ayuda · Comunidad: con 👎 el chat vuelve a buscar (las veces que diga el portal) antes de pedir «¿Qué faltó?».
#   attempt      0 = la respuesta a la pregunta; 1, 2, 3 = los intentos después de cada 👎
#   retry_of_id  la respuesta con 👎 que originó este intento
#   gap_counted  si su 👎 ya sumó la pregunta en «Preguntas sin respuesta» de Super Admin (portal de Dali)
class AddRetriesToPortalChatMessages < ActiveRecord::Migration[7.0]
  def change
    change_table :portal_chat_messages, bulk: true do |t|
      t.integer :attempt, null: false, default: 0
      t.bigint :retry_of_id
      t.boolean :gap_counted, null: false, default: false
    end
    add_index :portal_chat_messages, :retry_of_id
  end
end
