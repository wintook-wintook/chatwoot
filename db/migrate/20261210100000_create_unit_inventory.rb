# frozen_string_literal: true

# Plan-Venta-Unidades U1 — Inventario de unidades (autos, lotes, casas, maquinaria): piezas únicas que se venden una
# sola vez. Los tipos de unidad siguen el patrón de los tipos de equipo del Taller (palabras propias y campos con tipo).
#
# El módulo «Venta de unidades» es nuevo: en las cuentas que ya tienen módulos guardados nace APAGADO (si no, a todas
# les saldría en el menú); el Administrador lo prende en Ajustes › Tu empresa › Módulos.
class CreateUnitInventory < ActiveRecord::Migration[7.0]
  MODULE = 'unit_sales'

  def up
    create_unit_types
    create_inventory_units
    index_inventory_units
    module_off_for_existing_accounts
  end

  def down
    drop_table :inventory_units
    drop_table :unit_types
  end

  private

  def create_unit_types
    create_table :unit_types do |t|
      t.references :account, null: false, foreign_key: { on_delete: :cascade }, index: true
      t.string :name, null: false
      t.string :plural
      t.string :identifier_label, null: false, default: 'Clave'
      t.string :visit_label, null: false, default: 'Visita'
      t.string :location_label, null: false, default: 'Ubicación'
      t.jsonb :fields, null: false, default: []
      t.jsonb :aliases, null: false, default: []
      t.string :preset
      t.integer :position, null: false, default: 0
      t.boolean :active, null: false, default: true
      t.timestamps
    end
  end

  def create_inventory_units
    create_table :inventory_units do |t|
      t.references :account, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :unit_type, null: false, foreign_key: { on_delete: :restrict }, index: true
      t.string :code
      t.string :title, null: false, default: ''
      t.string :custom_title
      t.integer :status, null: false, default: 0
      t.decimal :price, precision: 14, scale: 2
      t.string :currency, null: false, default: 'MXN'
      t.jsonb :values, null: false, default: {}
      t.text :description
      t.string :location, :map_url
      t.references :owner_contact, foreign_key: { to_table: :contacts, on_delete: :nullify }, index: true
      t.bigint :cover_photo_id
      t.date :listed_on, null: false
      t.date :sold_on
      t.references :created_by, foreign_key: { to_table: :users, on_delete: :nullify }, index: false
      t.timestamps
    end
  end

  def index_inventory_units
    add_index :inventory_units, %i[account_id status]
    add_index :inventory_units, %i[account_id code], unique: true, where: "code IS NOT NULL AND code <> ''"
  end

  # Solo las cuentas con módulos guardados: las de antes (sin 'modules') se quedan como estaban.
  def module_off_for_existing_accounts
    now = Time.current.iso8601
    entry = { 'status' => 'active', 'free' => true, 'enabled' => false, 'initial' => true, 'at' => now }
    execute(<<~SQL.squish)
      UPDATE accounts
         SET custom_attributes = jsonb_set(custom_attributes, '{kontrolya,modules,#{MODULE}}', '#{entry.to_json}'::jsonb)
       WHERE custom_attributes -> 'kontrolya' ? 'modules'
         AND NOT (custom_attributes -> 'kontrolya' -> 'modules' ? '#{MODULE}')
    SQL
  end
end
