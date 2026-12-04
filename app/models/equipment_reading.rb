# == Schema Information
#
# Table name: equipment_readings
#
#  id                :bigint           not null, primary key
#  read_at           :datetime         not null
#  source            :string           default("manual"), not null
#  value             :decimal(12, 1)   not null
#  created_at        :datetime         not null
#  updated_at        :datetime         not null
#  account_id        :bigint           not null
#  case_ticket_id    :bigint
#  customer_asset_id :bigint           not null
#  user_id           :bigint
#
# Indexes
#
#  index_equipment_readings_on_account_id                     (account_id)
#  index_equipment_readings_on_case_ticket_id                 (case_ticket_id)
#  index_equipment_readings_on_customer_asset_id              (customer_asset_id)
#  index_equipment_readings_on_customer_asset_id_and_read_at  (customer_asset_id,read_at)
#  index_equipment_readings_on_user_id                        (user_id)
#
# Foreign Keys
#
#  fk_rails_...  (account_id => accounts.id) ON DELETE => cascade
#  fk_rails_...  (case_ticket_id => case_tickets.id) ON DELETE => nullify
#  fk_rails_...  (customer_asset_id => customer_assets.id) ON DELETE => cascade
#  fk_rails_...  (user_id => users.id) ON DELETE => nullify
#
# Plan-Servicio-Taller-Equipos T2 — una lectura del medidor de uso de un equipo (km u horas): al recibirlo en el taller,
# a mano, desde el portal del cliente o por WhatsApp. La más reciente queda en el equipo (meter_value / meter_read_at)
# y sirve para la garantía por uso y los mantenimientos por uso (MaintenancePlans::Usage).
class EquipmentReading < ApplicationRecord
  SOURCES = %w[reception manual portal whatsapp].freeze

  belongs_to :account
  belongs_to :customer_asset
  belongs_to :case_ticket, optional: true
  belongs_to :user, optional: true

  validates :value, numericality: { greater_than_or_equal_to: 0 }
  validates :source, inclusion: { in: SOURCES }

  scope :recent_first, -> { order(read_at: :desc, id: :desc) }

  after_create_commit :remember_on_asset

  # La anterior a esta (para avisar si la nueva es menor: error de captura).
  def previous = customer_asset.equipment_readings.where.not(id: id).where(read_at: ..read_at).recent_first.first

  def lower_than_previous? = previous.present? && value < previous.value

  private

  def remember_on_asset
    return if customer_asset.meter_read_at.present? && customer_asset.meter_read_at > read_at

    customer_asset.update_columns(meter_value: value, meter_read_at: read_at, updated_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
  end
end
