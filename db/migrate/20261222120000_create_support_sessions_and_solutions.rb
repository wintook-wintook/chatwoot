# Agente de soporte dentro de Dali (docs/agente_soporte_plan.md F0).
# support_sessions: cada problema que alguien expone (bitácora: qué revisó, qué encontró, cómo terminó).
# support_solutions: memoria GLOBAL de soluciones, sin datos de ninguna empresa (§7, D12).
class CreateSupportSessionsAndSolutions < ActiveRecord::Migration[7.0]
  def change
    create_solutions
    create_sessions
  end

  private

  def create_solutions
    create_table :support_solutions do |t|
      t.string :topic, null: false
      t.string :signature, null: false
      t.jsonb :codes, null: false, default: []
      t.string :title, null: false
      t.text :steps, null: false
      t.string :source, null: false, default: 'catalog'
      t.string :status, null: false, default: 'pending'
      t.integer :worked_count, null: false, default: 0
      t.integer :failed_count, null: false, default: 0
      t.jsonb :account_ids, null: false, default: []
      t.references :reviewed_by, foreign_key: { to_table: :users, on_delete: :nullify }
      t.datetime :reviewed_at
      t.datetime :last_suggested_at
      t.timestamps
    end
    add_index :support_solutions, [:signature, :status]
    add_index :support_solutions, :codes, using: :gin
    # Una sola solución de catálogo por firma (las escritas pueden repetirse hasta que Kontrolya las revise).
    add_index :support_solutions, :signature, unique: true, where: "source = 'catalog'", name: 'index_support_solutions_catalog_signature'
  end

  def create_sessions
    create_table :support_sessions do |t|
      t.references :account, null: false, foreign_key: { on_delete: :cascade }
      t.references :user, foreign_key: { on_delete: :nullify }
      t.string :source, null: false, default: 'panel'
      t.string :topic
      t.text :problem, null: false
      t.string :status, null: false, default: 'open'
      t.jsonb :checks, null: false, default: []
      t.jsonb :findings, null: false, default: []
      t.jsonb :suggested_solution_ids, null: false, default: []
      t.references :solution, foreign_key: { to_table: :support_solutions, on_delete: :nullify }
      t.text :resolution
      t.references :case_ticket, foreign_key: { on_delete: :nullify }
      t.datetime :closed_at
      t.timestamps
    end
    add_index :support_sessions, [:account_id, :created_at]
    add_index :support_sessions, [:status, :created_at]
  end
end
