# Un contacto en varias organizaciones (2026-12-09): además de su organización principal (contacts.organization_id),
# las otras con las que trabaja y su papel en cada una (contador, compras, dueño…). Con llaves foráneas.
class CreateContactOrganizations < ActiveRecord::Migration[7.0]
  def change
    create_table :contact_organizations do |t|
      t.references :account, null: false, foreign_key: { on_delete: :cascade }
      t.references :contact, null: false, foreign_key: { on_delete: :cascade }
      t.references :organization, null: false, foreign_key: { on_delete: :cascade }
      t.string :role
      t.timestamps
    end
    add_index :contact_organizations, %i[contact_id organization_id], unique: true
  end
end
