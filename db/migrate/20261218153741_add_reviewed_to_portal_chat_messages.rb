# Centro de ayuda · Comunidad (F6): el reporte del chat marca cada pregunta como revisada para que la lista no crezca sin fin.
class AddReviewedToPortalChatMessages < ActiveRecord::Migration[7.0]
  def change
    add_column :portal_chat_messages, :reviewed_at, :datetime
    add_column :portal_chat_messages, :reviewed_by_id, :bigint
  end
end
