# frozen_string_literal: true

# Plan-Encuestas E1 — módulo «Encuestas»: catálogo de encuestas, cuándo se mandan (disparadores), las invitaciones con su
# liga y un solo registro de respuestas de todo Kontrolya (casos, campañas, visitas, eventos, entrevistas, QR…).
# El módulo nace apagado en las cuentas que ya guardan sus módulos (como Venta de unidades).
class CreateSurveys < ActiveRecord::Migration[7.0]
  MODULE = 'surveys'

  def up
    create_surveys
    create_survey_triggers
    create_survey_invitations
    create_survey_responses
    module_off_for_existing_accounts
  end

  def down
    drop_table :survey_responses
    drop_table :survey_invitations
    drop_table :survey_triggers
    drop_table :surveys
  end

  private

  def create_surveys
    create_table :surveys do |t|
      t.references :account, null: false, foreign_key: { on_delete: :cascade }
      t.string :name, null: false
      t.text :description
      t.jsonb :questions, null: false, default: []
      t.jsonb :settings, null: false, default: {}
      t.string :preset
      t.string :public_token, null: false
      t.boolean :active, null: false, default: true
      t.references :created_by, foreign_key: { to_table: :users, on_delete: :nullify }
      t.timestamps
    end
    add_index :surveys, :public_token, unique: true
  end

  def create_survey_triggers
    create_table :survey_triggers do |t|
      t.references :account, null: false, foreign_key: { on_delete: :cascade }
      t.references :survey, null: false, foreign_key: { on_delete: :cascade }
      t.string :event, null: false
      t.jsonb :conditions, null: false, default: {}
      t.integer :delay_minutes, null: false, default: 0
      t.boolean :active, null: false, default: true
      t.timestamps
    end
    add_index :survey_triggers, %i[account_id event active]
  end

  def create_survey_invitations # rubocop:disable Metrics/MethodLength
    create_table :survey_invitations do |t|
      t.references :account, null: false, foreign_key: { on_delete: :cascade }
      t.references :survey, null: false, foreign_key: { on_delete: :cascade }
      t.references :survey_trigger, foreign_key: { on_delete: :nullify }
      t.references :contact, foreign_key: { on_delete: :cascade }
      t.bigint :organization_id
      t.bigint :case_ticket_id
      t.bigint :evaluated_user_id
      t.string :source_type
      t.bigint :source_id
      t.string :token, null: false
      t.string :channel
      t.integer :status, null: false, default: 0
      t.string :note
      t.datetime :send_at
      t.datetime :sent_at
      t.datetime :answered_at
      t.datetime :expires_at
      t.timestamps
    end
    add_index :survey_invitations, :token, unique: true
    add_index :survey_invitations, %i[account_id contact_id created_at], name: 'index_survey_invitations_on_contact'
    add_index :survey_invitations, %i[source_type source_id survey_id], name: 'index_survey_invitations_on_source'
    add_index :survey_invitations, %i[status send_at]
  end

  def create_survey_responses # rubocop:disable Metrics/MethodLength, Metrics/AbcSize
    create_table :survey_responses do |t|
      t.references :account, null: false, foreign_key: { on_delete: :cascade }
      t.references :survey, foreign_key: { on_delete: :nullify }
      t.references :survey_invitation, foreign_key: { on_delete: :nullify }
      t.references :contact, foreign_key: { on_delete: :nullify }
      t.bigint :organization_id
      t.bigint :case_ticket_id
      t.bigint :evaluated_user_id
      t.string :source_type
      t.bigint :source_id
      t.string :channel, null: false
      t.jsonb :answers, null: false, default: {}
      t.integer :nps
      t.decimal :csat, precision: 3, scale: 1
      t.integer :ces
      t.string :band
      t.boolean :low, null: false, default: false
      t.text :comment
      t.string :sentiment
      t.jsonb :themes, null: false, default: []
      t.bigint :recovery_case_id
      t.string :legacy_key
      t.references :created_by, foreign_key: { to_table: :users, on_delete: :nullify }
      t.datetime :answered_at, null: false
      t.timestamps
    end
    add_index :survey_responses, %i[account_id answered_at]
    add_index :survey_responses, %i[account_id contact_id answered_at], name: 'index_survey_responses_on_contact'
    add_index :survey_responses, %i[account_id evaluated_user_id], name: 'index_survey_responses_on_evaluated'
    add_index :survey_responses, %i[account_id organization_id], name: 'index_survey_responses_on_organization'
    add_index :survey_responses, :legacy_key, unique: true, where: 'legacy_key IS NOT NULL'
  end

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
