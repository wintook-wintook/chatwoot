# Ajustes › Reglas de uso › Reglas a auditar: qué se revisa a cada usuario (siguiente paso, agente de
# seguimiento, tareas vencidas…) y su tolerancia. Solo lo que la cuenta cambió (ver UsageRules::Catalog).
class AddUsageRulesToCaseSettings < ActiveRecord::Migration[7.0]
  def change
    add_column :case_settings, :usage_rules, :jsonb, default: {}, null: false
  end
end
