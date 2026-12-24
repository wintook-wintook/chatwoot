# Investigador de soporte · F7: qué tan seguro quedó (alta, media, baja, sin_causa), para medir si sirve.
class AddConfidenceToSupportInvestigations < ActiveRecord::Migration[7.0]
  def change
    add_column :support_investigations, :confidence, :string
  end
end
