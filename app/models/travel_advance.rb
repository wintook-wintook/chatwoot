# frozen_string_literal: true

# Control de viáticos: un anticipo a una persona para un viaje (fechas). Los gastos de esa persona en esas fechas se
# descuentan de él; al cerrar el viaje queda el saldo: si sobra, la persona lo regresa; si falta, se le reembolsa.
class TravelAdvance < ApplicationRecord
  STATUSES = %w[open settled].freeze

  belongs_to :account
  belongs_to :user, optional: true
  belongs_to :contact, optional: true
  belongs_to :created_by, class_name: 'User', optional: true
  belongs_to :settled_by, class_name: 'User', optional: true
  has_many :travel_expenses, dependent: :nullify

  validates :amount, numericality: { greater_than: 0 }
  validates :purpose, :starts_on, :ends_on, presence: true
  validates :status, inclusion: { in: STATUSES }
  validate :one_person

  scope :open, -> { where(status: 'open') }

  def person_name = user&.name || contact&.name

  # Lo gastado contra el anticipo (sin los rechazados) y el saldo: > 0 la persona regresa; < 0 se le reembolsa.
  def spent = travel_expenses.counted.sum(:amount)
  def balance = amount - spent

  private

  def one_person
    errors.add(:base, 'Elige a nombre de quién') if user_id.blank? == contact_id.blank?
  end
end
