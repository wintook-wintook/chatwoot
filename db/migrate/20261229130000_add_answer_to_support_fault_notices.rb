# Fallas conocidas · K4 (docs/dali_fallas_conocidas_plan.md): qué contestó la persona al aviso («Ya quedó» o «Sigue igual»), y de qué aviso es
# el mensaje de su chat.
class AddAnswerToSupportFaultNotices < ActiveRecord::Migration[7.0]
  def change
    change_table :support_fault_notices, bulk: true do |t|
      t.string :answer
      t.datetime :answered_at
    end
    add_reference :portal_chat_messages, :support_fault_notice, foreign_key: { on_delete: :nullify }
  end
end
