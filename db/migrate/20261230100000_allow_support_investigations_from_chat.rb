# Dali investiga en la plática · I2 (docs/dali_investiga_en_la_platica_plan.md): una investigación puede salir de una plática, sin caso.
# support_session_id solo lo traen esas; result es lo que concluyó (en las de un caso queda en su nota).
class AllowSupportInvestigationsFromChat < ActiveRecord::Migration[7.0]
  def change
    change_column_null :support_investigations, :case_ticket_id, true
    add_reference :support_investigations, :support_session, foreign_key: { on_delete: :cascade }
    add_column :support_investigations, :result, :jsonb
  end
end
