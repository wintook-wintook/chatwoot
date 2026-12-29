# Fallas conocidas · K3 (docs/dali_fallas_conocidas_plan.md): a quién se le avisó que una falla nuestra ya quedó. fixed_at es la corrección
# de la que se avisa: si la falla vuelve y se corrige otra vez, se avisa otra vez.
class CreateSupportFaultNotices < ActiveRecord::Migration[7.0]
  def change
    create_table :support_fault_notices do |t|
      t.references :case_ticket, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :account, null: false, foreign_key: { on_delete: :cascade }
      t.references :user, null: false, foreign_key: { on_delete: :cascade }
      t.references :support_session, foreign_key: { on_delete: :nullify }
      t.references :portal_chat, foreign_key: { on_delete: :nullify }
      t.text :content, null: false
      t.datetime :fixed_at, null: false
      t.datetime :sent_at
      t.jsonb :via, null: false, default: []
      t.timestamps
    end
    add_index :support_fault_notices, %i[case_ticket_id user_id fixed_at], unique: true, name: 'index_support_fault_notices_once'
  end
end
