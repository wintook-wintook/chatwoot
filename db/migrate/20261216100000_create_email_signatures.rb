# frozen_string_literal: true

# Catálogos › Firmas de correo (EmailSignature).
class CreateEmailSignatures < ActiveRecord::Migration[7.0]
  def change
    create_table :email_signatures do |t|
      t.references :account, null: false, foreign_key: { on_delete: :cascade }
      t.references :created_by, foreign_key: { to_table: :users, on_delete: :nullify }, index: false
      t.string :name, null: false
      t.boolean :principal, null: false, default: false
      t.string :layout, null: false, default: 'left'
      t.string :color, null: false, default: '#1f5fbf'
      t.jsonb :data, null: false, default: {}
      t.timestamps
    end
    add_index :email_signatures, 'account_id, lower(name)', unique: true, name: 'index_email_signatures_on_account_and_name'
  end
end
