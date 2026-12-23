# Centro de ayuda · Comunidad (F3): 👍 en comentarios y «¿Te sirvió este artículo?». Un voto por persona.
class CreatePortalVotesAndArticleFeedbacks < ActiveRecord::Migration[7.0]
  def change
    create_table :portal_comment_votes do |t|
      t.references :portal_comment, null: false, index: false
      t.string :voter_key, null: false
      t.timestamps
    end
    add_index :portal_comment_votes, [:portal_comment_id, :voter_key], unique: true

    create_table :article_feedbacks do |t|
      t.references :account, null: false, index: false
      t.references :portal, null: false, index: false
      t.references :article, null: false, index: false
      t.references :user, index: false
      t.string :voter_key, null: false
      t.string :value, null: false
      t.text :reason
      t.timestamps
    end
    add_index :article_feedbacks, [:article_id, :voter_key], unique: true
    add_index :article_feedbacks, [:portal_id, :value]
  end
end
