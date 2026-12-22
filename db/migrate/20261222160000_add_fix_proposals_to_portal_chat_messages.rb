# Agente de soporte · F23 (docs/agente_soporte_plan.md §10.2): las tarjetas «Arreglar» de una respuesta del chat del
# Centro de ayuda (con su ficha, que nunca sale al navegador) y cómo quedaron.
class AddFixProposalsToPortalChatMessages < ActiveRecord::Migration[7.0]
  def change
    add_column :portal_chat_messages, :fix_proposals, :jsonb, null: false, default: []
  end
end
