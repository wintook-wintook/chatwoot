# W2 (docs/dali_terceros_y_correo_plan.md §8): los avisos de Meta sobre la cuenta de WhatsApp (restricción, calidad, nombre…).
class CreateWhatsappAccountNotices < ActiveRecord::Migration[7.0]
  def change
    create_table :whatsapp_account_notices do |t|
      t.string :waba_id, null: false
      t.string :field, null: false
      t.string :event
      t.string :phone_number
      t.jsonb :details, null: false, default: {}
      t.datetime :occurred_at, null: false
      t.datetime :created_at, null: false
    end
    add_index :whatsapp_account_notices, [:waba_id, :occurred_at]
  end
end
