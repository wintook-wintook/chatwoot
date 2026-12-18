# 2026-12-18:
#   Cuentas alternas — una cuenta de práctica o demo que depende de una cuenta principal. Los usuarios permitidos son
#   sus account_users (solo usuarios de la principal); el resto vive en custom_attributes['alternate'].
#   Ligas de prueba de un agente — una página pública donde un prospecto platica con un agente (Motor 2.0) sin canal;
#   cada plática queda como conversación en la bandeja «Pruebas de agentes».
class CreateAlternatesAndAgentDemos < ActiveRecord::Migration[7.0]
  def change
    add_parent_account
    create_agent_demo_links
    create_agent_demo_chats
  end

  private

  def add_parent_account
    add_column :accounts, :parent_account_id, :integer
    add_index :accounts, :parent_account_id
    add_foreign_key :accounts, :accounts, column: :parent_account_id, on_delete: :nullify
  end

  def create_agent_demo_links
    create_table :agent_demo_links do |t|
      t.references :account, null: false, foreign_key: { on_delete: :cascade }
      t.references :tracking_template, null: false, foreign_key: { on_delete: :cascade }
      t.references :created_by, foreign_key: { to_table: :users, on_delete: :nullify }
      t.string :name, null: false
      t.string :token, null: false
      t.datetime :expires_at, null: false
      t.integer :max_messages, null: false, default: 40
      t.integer :daily_chats, null: false, default: 30
      t.boolean :active, null: false, default: true
      t.integer :opens_count, null: false, default: 0
      t.integer :chats_count, null: false, default: 0
      t.timestamps
    end
    add_index :agent_demo_links, :token, unique: true
  end

  def create_agent_demo_chats
    create_table :agent_demo_chats do |t|
      t.references :account, null: false, foreign_key: { on_delete: :cascade }
      t.references :agent_demo_link, null: false, foreign_key: { on_delete: :cascade }
      t.references :conversation, foreign_key: { on_delete: :nullify }
      t.references :contact, foreign_key: { on_delete: :nullify }
      t.string :token, null: false
      t.string :ip_digest
      t.jsonb :state, null: false, default: {}
      t.integer :messages_count, null: false, default: 0
      t.timestamps
    end
    add_index :agent_demo_chats, :token, unique: true
  end
end
