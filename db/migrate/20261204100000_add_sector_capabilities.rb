# Plan-Organizador-Sectores — lo que necesitan las capacidades de S1 Servicio técnico (Fase 1) y S2 Servicios
# profesionales (Fase 2). El sector y las capacidades de la cuenta van en accounts.custom_attributes (sin columna).
#   S1  renovaciones y lo incluido (contratos), horas cobrables y estimadas, pedido al proveedor en ventas,
#       calificar al cerrar, cobro por hitos
#   S2  calendario de obligaciones, documentos del cliente, pagos del cliente con comprobante
class AddSectorCapabilities < ActiveRecord::Migration[7.0]
  def change
    contracts_columns
    billable_columns
    add_column :case_tickets, :survey_requested_at, :datetime
    change_table :part_orders, bulk: true do |t|
      t.bigint :quote_id
      t.bigint :delivery_task_id
      t.datetime :customer_notified_at
    end
    create_quote_milestones
    create_obligations
    create_document_requests
    create_client_payments
  end

  private

  # Renovaciones (C-VENCE) y lo incluido (C-BOLSA).
  def contracts_columns
    add_column :contract_types, :automation, :jsonb, null: false, default: {}
    change_table :contracts, bulk: true do |t|
      t.jsonb :renewal, null: false, default: {}
      t.jsonb :included, null: false, default: {}
    end
  end

  # Horas cobrables (C-HORAS-COBR): cómo se cobra cada registro de tiempo y la tarifa del cliente
  # (lo estimado ya está: case_tickets.estimated_hours y budget_hours).
  def billable_columns
    add_column :case_time_entries, :billing, :string
    add_column :task_reports, :billing, :string # «Reportar actividad» y el reporte de cierre guardan ahí sus minutos
    add_column :organizations, :hourly_rate, :decimal, precision: 14, scale: 2
  end

  # Cobro por hitos (C-HITOS).
  def create_quote_milestones
    create_table :quote_milestones do |t|
      t.references :account, null: false, foreign_key: { on_delete: :cascade }
      t.references :quote, null: false, foreign_key: { on_delete: :cascade }
      t.integer :position, null: false, default: 0
      t.string :label, null: false
      t.decimal :percent, precision: 6, scale: 2
      t.decimal :amount, precision: 14, scale: 2, null: false, default: 0
      t.string :due_kind, null: false, default: 'manual'
      t.date :due_on
      t.string :status, null: false, default: 'pending'
      t.datetime :notified_at
      t.datetime :paid_at
      t.bigint :receivable_id
      t.timestamps
    end
  end

  # Calendario de obligaciones (C-OBLIG).
  def create_obligations
    create_obligation_types
    create_obligation_assignments
    create_client_obligations
  end

  def create_obligation_types
    create_table :obligation_types do |t|
      t.references :account, null: false, foreign_key: { on_delete: :cascade }
      t.string :name, null: false
      t.string :frequency, null: false, default: 'monthly'
      t.integer :due_day, null: false, default: 17
      t.integer :due_month
      t.string :preset
      t.boolean :active, null: false, default: true
      t.integer :position, null: false, default: 0
      t.timestamps
      t.index %i[account_id name], unique: true
    end
  end

  def create_obligation_assignments
    create_table :obligation_assignments do |t|
      t.references :account, null: false, foreign_key: { on_delete: :cascade }
      t.references :obligation_type, null: false, foreign_key: { on_delete: :cascade }
      t.bigint :organization_id, index: true
      t.bigint :contact_id, index: true
      t.bigint :user_id
      t.boolean :active, null: false, default: true
      t.timestamps
    end
  end

  def create_client_obligations
    create_table :client_obligations do |t|
      t.references :account, null: false, foreign_key: { on_delete: :cascade }
      t.references :obligation_assignment, null: false, foreign_key: { on_delete: :cascade }
      t.bigint :obligation_type_id, null: false, index: true
      t.string :period, null: false
      t.date :due_on, null: false
      t.string :status, null: false, default: 'pending'
      t.datetime :done_at
      t.bigint :done_by_id
      t.string :note
      t.bigint :reminder_task_id
      t.timestamps
      t.index %i[obligation_assignment_id period], unique: true
      t.index %i[account_id period]
    end
  end

  # Documentos del cliente (C-DOCS-MES): lo que debe mandar; cada periodo se vuelve una tarea del cliente.
  def create_document_requests
    create_table :document_requests do |t|
      t.references :account, null: false, foreign_key: { on_delete: :cascade }
      t.bigint :organization_id, index: true
      t.bigint :contact_id, index: true
      t.bigint :user_id
      t.string :name, null: false
      t.text :description
      t.string :frequency, null: false, default: 'monthly'
      t.integer :day, null: false, default: 5
      t.string :last_period
      t.boolean :active, null: false, default: true
      t.timestamps
    end
  end

  # Pagos del cliente (C-PAGO-CLI): con fecha límite; el cliente lo marca como hecho subiendo su comprobante.
  def create_client_payments
    create_table :client_payments do |t|
      t.references :account, null: false, foreign_key: { on_delete: :cascade }
      t.bigint :organization_id, index: true
      t.bigint :contact_id, index: true
      t.bigint :user_id
      t.string :concept, null: false
      t.decimal :amount, precision: 14, scale: 2
      t.string :currency, null: false, default: 'MXN'
      t.date :due_on, null: false
      t.string :status, null: false, default: 'pending'
      t.datetime :reported_at
      t.datetime :confirmed_at
      t.bigint :confirmed_by_id
      t.date :reminded_on
      t.string :note
      t.timestamps
      t.index %i[account_id status due_on]
    end
  end
end
