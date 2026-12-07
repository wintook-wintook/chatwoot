# == Schema Information
#
# Table name: maintenance_plans
#
#  id                :bigint           not null, primary key
#  active            :boolean          default(TRUE), not null
#  every             :integer          default(3), not null
#  every_usage       :integer
#  last_generated_at :datetime
#  lead_days         :integer          default(7), not null
#  next_due_on       :date             not null
#  next_due_usage    :decimal(12, 1)
#  notes             :text
#  notify_customer   :boolean          default(TRUE), not null
#  title             :string           not null
#  unit              :integer          default("month"), not null
#  created_at        :datetime         not null
#  updated_at        :datetime         not null
#  account_id        :bigint           not null
#  assignee_id       :bigint
#  case_type_id      :bigint           not null
#  contact_id        :bigint           not null
#  customer_asset_id :bigint
#  organization_id   :bigint
#
# Indexes
#
#  index_maintenance_plans_on_account_id              (account_id)
#  index_maintenance_plans_on_active_and_next_due_on  (active,next_due_on)
#  index_maintenance_plans_on_assignee_id             (assignee_id)
#  index_maintenance_plans_on_case_type_id            (case_type_id)
#  index_maintenance_plans_on_contact_id              (contact_id)
#  index_maintenance_plans_on_customer_asset_id       (customer_asset_id)
#  index_maintenance_plans_on_organization_id         (organization_id)
#
# Foreign Keys
#
#  fk_rails_...  (account_id => accounts.id)
#  fk_rails_...  (assignee_id => users.id) ON DELETE => nullify
#  fk_rails_...  (case_type_id => case_types.id)
#  fk_rails_...  (contact_id => contacts.id) ON DELETE => cascade
#  fk_rails_...  (customer_asset_id => customer_assets.id) ON DELETE => nullify
#  fk_rails_...  (organization_id => organizations.id) ON DELETE => nullify
#

# Plan-Trabajo-Campo R4 — mantenimiento recurrente de un cliente (un contrato):
# cada N semanas o meses genera solo una orden de trabajo del tipo elegido,
# `lead_days` antes de la fecha, y avisa al cliente (MaintenancePlans::Generator).
# Plan-Servicio-Taller-Equipos T6 — y/o cada N km u horas (`every_usage`, con el medidor del tipo de equipo): toca en
# `next_due_usage` según la lectura estimada (MaintenancePlans::Usage). Lo que llegue primero.
class MaintenancePlan < ApplicationRecord
  belongs_to :account
  belongs_to :contact
  include OrganizationLinked # Plan-Organizaciones O2
  belongs_to :customer_asset, optional: true
  belongs_to :case_type
  belongs_to :assignee, class_name: 'User', optional: true
  has_many :case_tickets, dependent: :nullify

  enum unit: { week: 0, month: 1 }

  validates :title, presence: true, length: { maximum: 200 }
  validates :every, numericality: { only_integer: true, greater_than: 0, less_than_or_equal_to: 60 }
  validates :lead_days, numericality: { only_integer: true, greater_than_or_equal_to: 0, less_than_or_equal_to: 60 }
  validates :next_due_on, presence: true
  validate :work_order_type
  validate :links_in_account
  validates :every_usage, numericality: { only_integer: true, greater_than: 0 }, allow_nil: true
  validate :usage_needs_meter

  before_validation :start_usage, if: -> { every_usage.present? && next_due_usage.nil? }

  scope :active, -> { where(active: true) }
  scope :due, ->(today = Date.current) { active.where('next_due_on - lead_days <= ?', today) }

  def interval
    week? ? every.weeks : every.months
  end

  # Por fecha, la siguiente fecha; por uso, el siguiente servicio desde lo que lleva ahora y la fecha desde hoy.
  def advance!(by: :date)
    next_on = by == :usage ? [next_due_on, Date.current + interval].max : next_due_on + interval
    update!(last_generated_at: Time.current, next_due_on: next_on, next_due_usage: next_usage)
  end

  def next_usage
    estimate = usage.estimate
    usage.applies? && estimate ? estimate.to_d + every_usage : next_due_usage
  end

  def usage = MaintenancePlans::Usage.new(self)

  def due_by_date?(today = Date.current) = active && next_due_on - lead_days <= today

  private

  def work_order_type
    errors.add(:case_type, 'debe ser un tipo de orden de trabajo') if case_type && !case_type.class_work_order?
  end

  def usage_needs_meter
    return if every_usage.blank?

    errors.add(:every_usage, 'necesita un equipo con medidor (km u horas)') unless customer_asset&.equipment_type&.meter?
  end

  def start_usage
    self.next_due_usage = customer_asset&.meter_value.to_d + every_usage.to_i
  end

  def links_in_account
    errors.add(:contact, 'no es de la cuenta') if contact && contact.account_id != account_id
    errors.add(:customer_asset, 'no es del cliente') if customer_asset && !customer_asset.owned_by?(contact_id, organization_id)
  end
end
