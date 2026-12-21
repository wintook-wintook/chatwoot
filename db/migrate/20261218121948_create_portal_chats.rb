# Centro de ayuda · Comunidad (F5): chat con IA del portal. Cada respuesta se califica 👍/👎.
class CreatePortalChats < ActiveRecord::Migration[7.0]
  def change
    create_chats
    create_messages
  end

  private

  def create_chats
    create_table :portal_chats do |t|
      t.references :account, null: false, index: false
      t.references :portal, null: false, index: false
      t.string :visitor_key, null: false
      t.references :user, index: false
      t.string :author_name
      t.string :author_email
      t.integer :questions_count, null: false, default: 0
      t.timestamps
    end
    add_index :portal_chats, [:portal_id, :visitor_key]
    add_index :portal_chats, [:portal_id, :updated_at]
  end

  def create_messages
    create_table :portal_chat_messages do |t|
      t.references :portal_chat, null: false, index: true
      t.string :role, null: false
      t.text :content, null: false
      t.jsonb :article_ids, null: false, default: []
      t.boolean :answered # rubocop:disable Rails/ThreeStateBooleanColumn -- solo las respuestas lo llevan; en preguntas va vacío
      t.string :rating
      t.text :reason
      t.timestamps
    end
    add_index :portal_chat_messages, [:rating, :created_at]
  end
end
