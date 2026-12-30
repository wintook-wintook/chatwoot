# Dali investiga en la plática · I4 (docs/dali_investiga_en_la_platica_plan.md): de qué investigación es un mensaje (el que avisa «lo reviso a
# fondo» y el que trae la respuesta), y cuándo se entregó.
class LinkPortalChatMessagesToInvestigations < ActiveRecord::Migration[7.0]
  def change
    add_reference :portal_chat_messages, :support_investigation, foreign_key: { on_delete: :nullify }
    add_column :support_investigations, :delivered_at, :datetime
  end
end
