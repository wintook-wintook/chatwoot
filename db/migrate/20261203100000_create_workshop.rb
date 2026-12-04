# Plan-Servicio-Taller-Equipos (T1–T8): tipos de equipo, recepción, lecturas del medidor, refacciones pedidas,
# autorizar por partes y mantenimientos por uso. Y Ajustes › Portales › Portal del cliente: qué ve el cliente en su
# portal (case_settings.client_portal).
class CreateWorkshop < ActiveRecord::Migration[7.0]
  def change
    create_equipment_types
    extend_customer_assets
    create_readings
    create_receptions
    create_part_orders
    add_column :quote_items, :accepted, :boolean # rubocop:disable Rails/ThreeStateBooleanColumn -- nulo = sin decidir
    change_table :maintenance_plans, bulk: true do |t|
      t.integer :every_usage
      t.decimal :next_due_usage, precision: 12, scale: 1
    end
    add_column :case_settings, :client_portal, :jsonb, null: false, default: {}
  end

  private

  def create_equipment_types
    create_table :equipment_types do |t|
      t.references :account, null: false, foreign_key: { on_delete: :cascade }
      t.string :name, null: false
      t.string :plural
      t.string :identifier_label, null: false, default: 'Serie'
      t.string :meter_unit
      t.string :technician_label, null: false, default: 'Técnico'
      t.jsonb :fields, null: false, default: []
      t.jsonb :intake_items, null: false, default: []
      t.string :preset
      t.integer :position, null: false, default: 0
      t.boolean :active, null: false, default: true
      t.timestamps
    end
  end

  def extend_customer_assets
    change_table :customer_assets, bulk: true do |t|
      t.references :equipment_type, foreign_key: { on_delete: :nullify }
      t.string :identifier
      t.string :identifier_key
      t.jsonb :fields, null: false, default: {}
      t.decimal :meter_value, precision: 12, scale: 1
      t.datetime :meter_read_at
    end
    add_index :customer_assets, %i[account_id identifier_key], unique: true, where: 'identifier_key IS NOT NULL',
                                                               name: 'index_customer_assets_on_account_identifier'
  end

  def create_readings
    create_table :equipment_readings do |t|
      t.references :account, null: false, foreign_key: { on_delete: :cascade }
      t.references :customer_asset, null: false, foreign_key: { on_delete: :cascade }
      t.references :case_ticket, foreign_key: { on_delete: :nullify }
      t.references :user, foreign_key: { on_delete: :nullify }
      t.decimal :value, precision: 12, scale: 1, null: false
      t.datetime :read_at, null: false
      t.string :source, null: false, default: 'manual'
      t.timestamps
    end
    add_index :equipment_readings, %i[customer_asset_id read_at]
  end

  def create_receptions
    create_table :equipment_receptions do |t|
      t.references :account, null: false, foreign_key: { on_delete: :cascade }
      t.references :case_ticket, null: false, foreign_key: { on_delete: :cascade }, index: { unique: true }
      t.references :customer_asset, foreign_key: { on_delete: :nullify }
      t.references :user, foreign_key: { on_delete: :nullify }
      t.decimal :meter_value, precision: 12, scale: 1
      t.jsonb :answers, null: false, default: {}
      t.text :reported_fault
      t.datetime :promised_at
      t.text :signature
      t.string :signed_by
      t.timestamps
    end
  end

  def create_part_orders
    create_table :part_orders do |t|
      t.references :account, null: false, foreign_key: { on_delete: :cascade }
      t.references :case_ticket, null: false, foreign_key: { on_delete: :cascade }
      t.references :catalog_item, foreign_key: { on_delete: :nullify }
      t.references :user, foreign_key: { on_delete: :nullify }
      t.string :description, null: false
      t.decimal :quantity, precision: 12, scale: 2, null: false, default: 1
      t.string :supplier
      t.decimal :unit_cost, precision: 14, scale: 2
      t.date :expected_on
      t.integer :status, null: false, default: 0
      t.datetime :arrived_at
      t.timestamps
    end
  end
end
