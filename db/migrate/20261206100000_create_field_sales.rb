# Ventas en campo (2026-12-01, rama 1dic): vendedores, choferes, sus vehículos y su dinero.
# - «Uso interno»: las organizaciones que son la propia empresa (Ajustes › Tu empresa › Uso interno); fuera de ventas,
#   cobranza, campañas y embudo. Ahí viven los camiones y los choferes.
# - Control de viáticos (capacidad :travel_expenses): gastos de vendedores y choferes con su ticket, y anticipos que se
#   comprueban con esos gastos; «a nombre de» un usuario (user_id) o un chofer que no es usuario (contact_id).
# - Venta en ruta y reparto (capacidad :route_sales): rutas, visitas y pedidos (una cotización con order_status);
#   repartos con la liga fija del chofer (funciona sin señal) y su liquidación.
# - Cobranza › «Registrar pago»: el pago a mano de lo que nació en Kontrolya (crédito de ruta, hitos).
# - Vencimientos del cliente (va con Obligaciones): e.firma, CSD y otros, con avisos antes de que venzan.
class CreateFieldSales < ActiveRecord::Migration[7.0]
  def change
    internal_use
    create_travel_advances
    create_travel_expenses
    fleet_columns
    create_routes
    create_route_visits
    order_columns
    create_delivery_runs
    create_delivery_stops
    payment_columns
    create_client_deadlines
  end

  private

  def internal_use
    add_column :organizations, :internal_use, :boolean, null: false, default: false
    add_index :organizations, :account_id, where: 'internal_use', name: 'index_organizations_internal_use'
  end

  def create_travel_advances
    create_table :travel_advances do |t|
      t.references :account, null: false, foreign_key: { on_delete: :cascade }
      t.bigint :user_id, index: true
      t.bigint :contact_id, index: true
      t.decimal :amount, precision: 14, scale: 2, null: false
      t.string :currency, null: false, default: 'MXN'
      t.string :purpose, null: false
      t.date :starts_on, null: false
      t.date :ends_on, null: false
      t.string :status, null: false, default: 'open'
      t.datetime :settled_at
      t.bigint :settled_by_id
      t.bigint :created_by_id
      t.string :note
      t.timestamps
      t.index %i[account_id status]
    end
  end

  def create_travel_expenses
    create_table :travel_expenses do |t|
      t.references :account, null: false, foreign_key: { on_delete: :cascade }
      t.bigint :user_id, index: true
      t.bigint :contact_id, index: true
      t.bigint :recorded_by_id
      t.date :spent_on, null: false
      t.string :category, null: false
      t.decimal :amount, precision: 14, scale: 2, null: false
      t.string :currency, null: false, default: 'MXN'
      t.boolean :invoice, null: false, default: false
      t.bigint :customer_asset_id
      t.bigint :organization_id
      t.bigint :travel_advance_id, index: true
      t.string :note
      review_columns(t)
      t.timestamps
      t.index %i[account_id status spent_on]
    end
  end

  # Revisión y reembolso: pending → approved | rejected (con motivo) → reimbursed.
  def review_columns(table)
    table.string :status, null: false, default: 'pending'
    table.bigint :reviewed_by_id
    table.datetime :reviewed_at
    table.string :reject_reason
    table.datetime :reimbursed_at
    table.bigint :reimbursed_by_id
  end

  # Flotilla: qué equipos de tu empresa son de reparto, el chofer habitual de cada camión y la liga fija del chofer.
  # Vencimientos del cliente: qué vence (efirma, csd, other + label), cuándo, de qué RFC y número de certificado (leídos
  # del .cer, que se guarda con Active Storage), su responsable y el último aviso que se dio (60, 30, 7 o 0 días antes).
  def create_client_deadlines
    create_table :client_deadlines do |t|
      t.bigint :account_id, null: false
      t.bigint :organization_id, null: false
      t.bigint :user_id
      t.string :kind, null: false, default: 'efirma'
      t.string :label
      t.date :expires_on, null: false
      t.string :rfc
      t.string :serial
      t.integer :notified_days
      t.timestamps
    end
    add_index :client_deadlines, %i[account_id expires_on]
    add_index :client_deadlines, :organization_id
  end

  # Registrar pago: quién, cómo y cuándo pagó (el comprobante va con Active Storage).
  def payment_columns
    add_column :receivable_events, :user_id, :bigint
    add_column :receivable_events, :payment_method, :string
    add_column :receivable_events, :paid_on, :date
    add_column :receivable_events, :note, :string
  end

  def fleet_columns
    add_column :customer_assets, :delivery_vehicle, :boolean, null: false, default: false # solo equipos de uso interno
    add_column :customer_assets, :default_driver_id, :bigint
    add_column :contacts, :driver_token, :string
    add_index :contacts, :driver_token, unique: true, where: 'driver_token IS NOT NULL'
  end

  def create_routes
    create_table :sales_routes do |t|
      t.references :account, null: false, foreign_key: { on_delete: :cascade }
      t.string :name, null: false
      t.bigint :user_id, index: true
      t.integer :weekdays, array: true, null: false, default: []
      t.boolean :active, null: false, default: true
      t.timestamps
    end
    create_table :sales_route_stops do |t|
      t.references :account, null: false, foreign_key: { on_delete: :cascade }
      t.references :sales_route, null: false, foreign_key: { on_delete: :cascade }
      t.bigint :contact_id, null: false
      t.integer :position, null: false, default: 0
      t.timestamps
      t.index %i[sales_route_id contact_id], unique: true
    end
  end

  def create_route_visits
    create_table :route_visits do |t|
      t.references :account, null: false, foreign_key: { on_delete: :cascade }
      t.bigint :sales_route_id
      t.bigint :user_id, null: false
      t.bigint :contact_id, null: false
      t.date :visit_on, null: false
      t.string :status, null: false, default: 'pending'
      t.string :no_sale_reason
      t.bigint :quote_id
      t.datetime :checked_in_at
      t.timestamps
      t.index %i[user_id visit_on contact_id], unique: true
      t.index %i[account_id visit_on]
    end
  end

  # Un pedido es una cotización con order_status (to_fulfill → in_delivery → delivered | partial | cancelled).
  def order_columns
    change_table :quotes, bulk: true do |t|
      t.string :order_status
      t.bigint :route_visit_id
      t.string :client_ref # el celular lo manda sin señal y reintenta: no se duplica
      t.index %i[account_id order_status]
      t.index %i[account_id client_ref], unique: true, where: 'client_ref IS NOT NULL'
    end
  end

  def create_delivery_runs
    create_table :delivery_runs do |t|
      t.references :account, null: false, foreign_key: { on_delete: :cascade }
      t.date :run_on, null: false
      t.bigint :customer_asset_id
      t.bigint :driver_id
      t.string :status, null: false, default: 'open'
      t.string :token, null: false
      t.datetime :sent_at
      t.datetime :last_report_at # la última vez que la liga del chofer reportó
      t.decimal :cash_counted, precision: 14, scale: 2
      t.datetime :settled_at
      t.bigint :settled_by_id
      t.bigint :created_by_id
      t.string :note
      t.timestamps
      t.index :token, unique: true
      t.index %i[account_id run_on]
    end
  end

  def create_delivery_stops
    create_table :delivery_stops do |t|
      t.references :account, null: false, foreign_key: { on_delete: :cascade }
      t.references :delivery_run, null: false, foreign_key: { on_delete: :cascade }
      t.bigint :quote_id, null: false
      t.integer :position, null: false, default: 0
      t.string :status, null: false, default: 'pending'
      t.string :received_by
      t.text :signature
      t.string :note
      t.decimal :collected, precision: 14, scale: 2, null: false, default: 0
      t.string :payment_method
      t.datetime :delivered_at
      t.timestamps
      t.index :quote_id
    end
  end
end
