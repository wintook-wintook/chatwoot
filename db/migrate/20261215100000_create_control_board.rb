# Tablero de control (Plan-Informes-BI, BI0 + BI1, 2026-12-11).
#   BI0: costo en cada partida (quote_items.unit_cost), fotos diarias de las métricas «de foto» (bi_snapshots) y el
#        consumo de IA consultable por día (ai_usage_daily).
#   BI1: tableros (bi_dashboards) con sus indicadores (bi_indicators: la pieza central; la vista se genera, no se guarda
#        gráfica ni posición), cada revisión del control (bi_indicator_checks), lo que se propuso o hizo
#        (bi_interventions) y lo que pidieron y no hay (bi_requests: casos B, C y D).
class CreateControlBoard < ActiveRecord::Migration[7.0]
  def change # rubocop:disable Metrics/MethodLength, Metrics/AbcSize
    add_column :quote_items, :unit_cost, :decimal, precision: 14, scale: 2

    create_table :bi_snapshots do |t|
      t.references :account, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.string :metric, null: false
      t.date :taken_on, null: false
      t.jsonb :data, null: false, default: {}
      t.datetime :created_at, null: false
    end
    add_index :bi_snapshots, [:account_id, :metric, :taken_on], unique: true

    create_table :ai_usage_daily do |t| # rubocop:disable Rails/CreateTableWithTimestamps -- un renglón por día (day)
      t.references :account, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.date :day, null: false
      t.string :source, null: false
      t.string :model, null: false, default: ''
      t.integer :calls, null: false, default: 0
      t.bigint :prompt_tokens, null: false, default: 0
      t.bigint :completion_tokens, null: false, default: 0
      t.decimal :cost_usd, precision: 12, scale: 4, null: false, default: 0
    end
    add_index :ai_usage_daily, [:account_id, :day, :source, :model], unique: true, name: 'index_ai_usage_daily_unique'

    create_table :bi_dashboards do |t|
      t.references :account, null: false, foreign_key: { on_delete: :cascade }
      t.references :user, foreign_key: { on_delete: :nullify }, index: false
      t.string :name, null: false
      t.string :area, null: false, default: 'free'
      t.string :shared, null: false, default: 'all'
      t.jsonb :access_role_ids, null: false, default: []
      t.jsonb :filters, null: false, default: {}
      t.string :template_key
      t.integer :position, null: false, default: 0
      t.jsonb :sections, null: false, default: [] # [{ key, name }] secciones propias; vacío = por área
      t.jsonb :stats, null: false, default: {}
      t.timestamps
    end

    create_table :bi_indicators do |t|
      t.references :account, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :bi_dashboard, null: false, foreign_key: { on_delete: :cascade }
      t.string :title, null: false
      t.string :area, null: false, default: 'sales'
      t.string :kind, null: false, default: 'metric'
      t.jsonb :spec, null: false, default: {}
      t.jsonb :companion_spec
      t.jsonb :control
      t.string :state, null: false, default: 'learning'
      t.date :learning_until
      t.boolean :pinned, null: false, default: false # «Lo principal»
      t.string :section # la sección propia del tablero (key); nil = por área
      t.string :size, null: false, default: 'medium' # small · medium · large
      t.boolean :verified, null: false, default: true
      t.integer :position, null: false, default: 0
      t.string :last_color
      t.jsonb :last_result, null: false, default: {}
      t.datetime :last_checked_at
      t.datetime :last_alert_at
      t.timestamps
    end
    add_index :bi_indicators, [:account_id, :last_checked_at]

    create_table :bi_indicator_checks do |t|
      t.references :account, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :bi_indicator, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.jsonb :value, null: false, default: {}
      t.string :color, null: false
      t.boolean :fired, null: false, default: false
      t.text :diagnosis
      t.datetime :created_at, null: false
    end
    add_index :bi_indicator_checks, [:bi_indicator_id, :created_at]

    create_table :bi_interventions do |t|
      t.references :account, null: false, foreign_key: { on_delete: :cascade }
      t.references :bi_indicator, null: false, foreign_key: { on_delete: :cascade }
      t.string :action, null: false
      t.string :status, null: false, default: 'proposed'
      t.string :color
      t.jsonb :payload, null: false, default: {}
      t.text :diagnosis
      t.references :decided_by, foreign_key: { to_table: :users, on_delete: :nullify }, index: false
      t.datetime :decided_at
      t.jsonb :result, null: false, default: {}
      t.timestamps
    end
    add_index :bi_interventions, [:bi_indicator_id, :status]

    create_table :bi_requests do |t|
      t.references :account, null: false, foreign_key: { on_delete: :cascade }
      t.references :user, foreign_key: { on_delete: :nullify }, index: false
      t.text :question, null: false
      t.string :case_kind, null: false, default: 'B'
      t.text :missing
      t.string :source, null: false, default: 'dali'
      t.string :status, null: false, default: 'new'
      t.timestamps
    end
  end
end
