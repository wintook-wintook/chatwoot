# frozen_string_literal: true

# Plan-Constructor-CRM K1 — el plano de la cuenta: cómo debe quedar su Kontrolya. Dali solo edita el plano (el
# borrador); «Construir» lo aplica con lo que ya existe y guarda qué creó para poder deshacerlo. Cada construcción
# queda como versión (built / undone) y la plática sigue en un borrador nuevo.
class CreateAccountBlueprints < ActiveRecord::Migration[7.0]
  def change
    create_table :account_blueprints do |t|
      t.references :account, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :user, foreign_key: { on_delete: :nullify }, index: false
      t.string :status, null: false, default: 'draft'
      t.jsonb :data, null: false, default: {}
      t.jsonb :messages, null: false, default: []
      t.jsonb :result, null: false, default: {}
      t.datetime :built_at
      t.timestamps
    end
    add_index :account_blueprints, %i[account_id status]
  end
end
