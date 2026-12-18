# frozen_string_literal: true

# Súper Administrador › Planes (2026-12-16): el catálogo de planes de licencia. Un plan nunca se borra: se descontinúa
# (ya no se asigna a cuentas nuevas) y quien lo tiene lo conserva. Cada cambio queda en su bitácora.
# Etapa 1: solo el catálogo; todavía no se asigna a las cuentas.
class CreateLicensePlans < ActiveRecord::Migration[7.0]
  def change # rubocop:disable Metrics/MethodLength, Metrics/AbcSize
    create_table :license_plans do |t|
      t.string :key, null: false
      t.string :name, null: false
      t.string :status, null: false, default: 'on_sale'
      t.jsonb :modules, null: false, default: []
      t.integer :users_included
      t.boolean :extra_users, null: false, default: true
      t.jsonb :limits, null: false, default: {}
      t.integer :trial_days, null: false, default: 16
      t.references :next_plan, foreign_key: { to_table: :license_plans, on_delete: :nullify }
      t.boolean :default_for_new, null: false, default: false
      t.boolean :free, null: false, default: false
      t.integer :price_cents
      t.string :currency, null: false, default: 'MXN'
      t.string :period, null: false, default: 'monthly'
      t.date :offer_from
      t.date :offer_until
      t.text :notes
      t.timestamps
    end
    add_index :license_plans, :key, unique: true
    add_index :license_plans, :default_for_new, unique: true, where: 'default_for_new', name: 'index_license_plans_one_default'

    create_table :license_plan_events do |t|
      t.references :license_plan, null: false, foreign_key: { on_delete: :cascade }
      t.string :actor
      t.string :summary, null: false
      t.jsonb :changes_made, null: false, default: {}
      t.datetime :created_at, null: false
    end
  end
end
