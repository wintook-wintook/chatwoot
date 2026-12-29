# Soporte: configuración o código · G2: de qué es la falla, ya comprobado (Support::Investigator::Verdict).
class AddVerdictToSupportInvestigations < ActiveRecord::Migration[7.0]
  def change
    add_column :support_investigations, :verdict, :string
  end
end
