# Centro de ayuda · Comunidad (F1): comentarios al final de cada artículo del portal público.
class CreatePortalComments < ActiveRecord::Migration[7.0]
  def change
    create_table :portal_comments do |t|
      t.references :account, null: false, index: true
      t.references :portal, null: false, index: false
      t.references :article, null: false, index: false
      t.references :parent, index: true
      t.string :kind, null: false, default: 'opinion'
      t.text :body, null: false
      t.string :status, null: false, default: 'pending'
      t.boolean :solution, null: false, default: false
      t.integer :votes_count, null: false, default: 0
      t.string :author_name, null: false
      t.references :user, index: true
      t.string :author_email
      t.references :moderated_by, index: false
      t.datetime :moderated_at
      t.timestamps
    end
    add_index :portal_comments, [:article_id, :status, :created_at]
    add_index :portal_comments, [:portal_id, :status]
  end
end
