# == Schema Information
#
# Table name: part_orders
#
#  id              :bigint           not null, primary key
#  arrived_at      :datetime
#  description     :string           not null
#  expected_on     :date
#  quantity        :decimal(12, 2)   default(1.0), not null
#  status          :integer          default("ordered"), not null
#  supplier        :string
#  unit_cost       :decimal(14, 2)
#  created_at      :datetime         not null
#  updated_at      :datetime         not null
#  account_id      :bigint           not null
#  case_ticket_id  :bigint           not null
#  catalog_item_id :bigint
#  user_id         :bigint
#
# Indexes
#
#  index_part_orders_on_account_id       (account_id)
#  index_part_orders_on_case_ticket_id   (case_ticket_id)
#  index_part_orders_on_catalog_item_id  (catalog_item_id)
#  index_part_orders_on_user_id          (user_id)
#
# Foreign Keys
#
#  fk_rails_...  (account_id => accounts.id) ON DELETE => cascade
#  fk_rails_...  (case_ticket_id => case_tickets.id) ON DELETE => cascade
#  fk_rails_...  (catalog_item_id => catalog_items.id) ON DELETE => nullify
#  fk_rails_...  (user_id => users.id) ON DELETE => nullify
#
# Plan-Servicio-Taller-Equipos T4 — una refacción pedida a un proveedor para una orden (sin inventario): qué, a quién,
# cuánto cuesta y cuándo llega. La orden muestra «Esperando: balatas (llega jueves)»; al llegar la última, la orden que
# esperaba refacción pasa a «En reparación» y se avisa (Workshop::Parts).
class PartOrder < ApplicationRecord
  belongs_to :account
  belongs_to :case_ticket
  belongs_to :catalog_item, optional: true
  belongs_to :user, optional: true
  # Plan-Organizador-Sectores F1.4 — pedido al proveedor de una venta: la cotización ganada y la tarea de entrega.
  belongs_to :quote, optional: true
  belongs_to :delivery_task, class_name: 'CaseTask', optional: true

  enum status: { ordered: 0, arrived: 1, cancelled: 2 }

  validates :description, presence: true, length: { maximum: 200 }
  validates :quantity, numericality: { greater_than: 0 }
  validates :unit_cost, numericality: { greater_than_or_equal_to: 0 }, allow_nil: true
  validates :supplier, length: { maximum: 120 }

  scope :pending, -> { where(status: :ordered) }

  def total_cost = (unit_cost.to_d * quantity.to_d).round(2)
end
