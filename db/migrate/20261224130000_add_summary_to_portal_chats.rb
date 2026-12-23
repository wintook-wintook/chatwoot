# Soporte eficiente · memoria larga (docs/soporte_eficiente_plan.md): el resumen de lo que ya no cabe en los últimos mensajes
# que lee el modelo. summary_until_id: hasta qué mensaje llega.
class AddSummaryToPortalChats < ActiveRecord::Migration[7.0]
  def change
    change_table :portal_chats, bulk: true do |t|
      t.text :summary
      t.bigint :summary_until_id
    end
  end
end
