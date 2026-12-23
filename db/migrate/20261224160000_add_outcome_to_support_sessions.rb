# Soporte eficiente · F3 (docs/soporte_eficiente_plan.md): cuántas veces dijo «Sigue igual» en esta revisión.
class AddOutcomeToSupportSessions < ActiveRecord::Migration[7.0]
  def change
    add_column :support_sessions, :still_failing_count, :integer, null: false, default: 0
  end
end
