# Catálogos › Condiciones generales — bloques de texto de condiciones (con variables) que se eligen en la cotización.
# La cotización guarda cuál se eligió y una copia de su contenido (lo enviado no cambia si después se edita).
# terms_legacy: las cotizaciones ya enviadas o cerradas al llegar esto siguen con la regla de antes (sus condiciones
# escritas tapan las del formato); las demás usan la nueva (si el formato trae condiciones, mandan las del formato).
class CreateGeneralConditions < ActiveRecord::Migration[7.0]
  def up
    create_table :general_conditions do |t|
      t.references :account, null: false, foreign_key: true
      t.string :title, null: false, limit: 100
      t.text :body, null: false
      t.boolean :active, null: false, default: true
      t.timestamps
    end
    add_index :general_conditions, 'account_id, LOWER(title)', unique: true, name: 'index_general_conditions_on_account_and_title'

    add_reference :quotes, :general_condition, foreign_key: { on_delete: :nullify }
    add_column :quotes, :general_condition_text, :text
    add_column :quotes, :terms_legacy, :boolean, null: false, default: false
    execute 'UPDATE quotes SET terms_legacy = TRUE WHERE status <> 0' # 0 = draft
  end

  def down
    remove_column :quotes, :terms_legacy
    remove_column :quotes, :general_condition_text
    remove_reference :quotes, :general_condition, foreign_key: true
    drop_table :general_conditions
  end
end
