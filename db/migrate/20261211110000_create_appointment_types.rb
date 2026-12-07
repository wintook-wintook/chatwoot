# frozen_string_literal: true

# Plan-Agenda-Citas — base: tipos de cita por cuenta (una sola configuración para agentes, Dali y la Agenda) con quién
# atiende. Módulo «Agenda avanzada» (booking_pro): horario por persona con excepciones, recursos (cabina, sillón…) y lista
# de espera. La cita (case_meetings) guarda su tipo, de dónde salió, su recurso, el anticipo y la confirmación.
class CreateAppointmentTypes < ActiveRecord::Migration[7.0]
  MODULE = 'booking_pro'

  def up
    create_appointment_types
    create_hosts
    create_booking_schedules
    create_booking_resources
    create_waitlist
    extend_case_meetings
    module_off_for_existing_accounts
  end

  def down
    remove_meeting_columns
    drop_table :booking_waitlist_entries
    drop_table :booking_resources
    drop_table :booking_schedules
    drop_table :appointment_type_hosts
    drop_table :appointment_types
  end

  private

  def create_appointment_types # rubocop:disable Metrics/MethodLength
    create_table :appointment_types do |t|
      t.references :account, null: false, foreign_key: { on_delete: :cascade }
      t.string :name, null: false
      t.text :description
      t.string :color
      t.boolean :active, null: false, default: true
      t.string :duration_mode, null: false, default: 'fixed'
      t.integer :minutes, null: false, default: 60
      t.jsonb :catalog_item_ids, null: false, default: []
      t.string :modality, null: false, default: 'in_person'
      t.string :location
      t.string :assignment, null: false, default: 'any'
      t.boolean :customer_chooses, null: false, default: false
      t.text :policy
      t.jsonb :reminder, null: false, default: {}
      t.jsonb :rules, null: false, default: {}
      t.jsonb :deposit, null: false, default: {}
      t.jsonb :resource_ids, null: false, default: []
      t.string :public_token, null: false
      t.boolean :public, null: false, default: false
      t.integer :position, null: false, default: 0
      t.timestamps
    end
    add_index :appointment_types, :public_token, unique: true
  end

  def create_hosts
    create_table :appointment_type_hosts do |t|
      t.references :appointment_type, null: false, foreign_key: { on_delete: :cascade }
      t.references :user, null: false, foreign_key: { on_delete: :cascade }
      t.jsonb :catalog_item_ids, null: false, default: []
      t.integer :weight, null: false, default: 1
      t.timestamps
    end
    add_index :appointment_type_hosts, %i[appointment_type_id user_id], unique: true, name: 'index_appointment_type_hosts_unique'
  end

  # Módulo: horario semanal por persona o recurso, con excepciones (vacaciones, festivos, un día con otro horario).
  def create_booking_schedules
    create_table :booking_schedules do |t|
      t.references :account, null: false, foreign_key: { on_delete: :cascade }
      t.references :user, foreign_key: { on_delete: :cascade }
      t.bigint :booking_resource_id
      t.jsonb :weekly, null: false, default: {}
      t.jsonb :exceptions, null: false, default: []
      t.timestamps
    end
    add_index :booking_schedules, %i[account_id user_id], unique: true, where: 'user_id IS NOT NULL', name: 'index_booking_schedules_user'
  end

  def create_booking_resources
    create_table :booking_resources do |t|
      t.references :account, null: false, foreign_key: { on_delete: :cascade }
      t.string :name, null: false
      t.string :kind
      t.boolean :active, null: false, default: true
      t.timestamps
    end
  end

  def create_waitlist
    create_table :booking_waitlist_entries do |t|
      t.references :account, null: false, foreign_key: { on_delete: :cascade }
      t.references :appointment_type, null: false, foreign_key: { on_delete: :cascade }
      t.references :contact, null: false, foreign_key: { on_delete: :cascade }
      t.bigint :user_id
      t.date :from_date
      t.date :to_date
      t.string :note
      t.integer :status, null: false, default: 0
      t.datetime :offered_at
      t.timestamps
    end
  end

  def extend_case_meetings
    change_table :case_meetings, bulk: true do |t|
      t.bigint :appointment_type_id
      t.string :booking_source
      t.bigint :booking_resource_id
      t.string :deposit_status
      t.decimal :deposit_amount, precision: 12, scale: 2
      t.string :confirmation_status
      t.datetime :confirmation_requested_at
      t.datetime :no_show_at
    end
    add_index :case_meetings, :appointment_type_id
    add_index :case_meetings, :booking_resource_id
  end

  def remove_meeting_columns
    change_table :case_meetings, bulk: true do |t|
      t.remove :appointment_type_id, :booking_source, :booking_resource_id, :deposit_status, :deposit_amount,
               :confirmation_status, :confirmation_requested_at, :no_show_at
    end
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
