# Investigador de soporte · F6: topes y bitácora de cada investigación.
class CreateSupportInvestigations < ActiveRecord::Migration[7.0]
  def change
    create_table :support_investigations do |t|
      t.bigint :account_id, null: false
      t.bigint :case_ticket_id, null: false
      t.bigint :requested_by_id
      t.string :status, null: false, default: 'running'
      t.string :stop_reason
      t.integer :steps_count, null: false, default: 0
      t.decimal :cost_usd, precision: 10, scale: 5, null: false, default: 0
      t.datetime :finished_at
      t.timestamps
    end
    add_index :support_investigations, [:case_ticket_id, :created_at]
    add_index :support_investigations, :created_at
    create_steps
  end

  private

  def create_steps
    create_table :support_investigation_steps do |t|
      t.references :support_investigation, null: false, index: true
      t.string :tool, null: false
      t.jsonb :params, null: false, default: {}
      t.string :status, null: false
      t.integer :output_chars, null: false, default: 0
      t.integer :duration_ms, null: false, default: 0
      t.datetime :created_at, null: false
    end
  end
end
