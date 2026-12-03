# frozen_string_literal: true

# Control de viáticos (capacidad :travel_expenses): un gasto con su ticket, a nombre de un usuario (vendedor) o de un
# chofer que no es usuario (contacto de una organización de uso interno). Lo registra él mismo o el capturista.
#   pending → approved | rejected (con motivo) → reimbursed (solo los que no van contra un anticipo)
# Si cae en las fechas de un anticipo abierto de la misma persona, se descuenta de ese anticipo (TravelAdvance).
class TravelExpense < ApplicationRecord
  CATEGORIES = %w[fuel tolls food lodging parking parts other].freeze
  STATUSES = %w[pending approved rejected reimbursed].freeze

  belongs_to :account
  belongs_to :user, optional: true
  belongs_to :contact, optional: true
  belongs_to :recorded_by, class_name: 'User', optional: true
  belongs_to :reviewed_by, class_name: 'User', optional: true
  belongs_to :customer_asset, optional: true
  belongs_to :organization, optional: true
  belongs_to :travel_advance, optional: true
  has_one_attached :receipt

  validates :category, inclusion: { in: CATEGORIES }
  validates :status, inclusion: { in: STATUSES }
  validates :amount, numericality: { greater_than: 0 }
  validates :spent_on, presence: true
  validate :one_person
  validate :same_account

  scope :counted, -> { where(status: %w[pending approved reimbursed]) }

  def person_name = user&.name || contact&.name

  def editable? = status == 'pending'

  private

  def one_person
    errors.add(:base, 'Elige a nombre de quién') if user_id.blank? == contact_id.blank?
  end

  # La persona, el camión y la empresa tienen que ser de esta cuenta.
  def same_account
    errors.add(:user_id, :invalid) if user && account.users.where(id: user.id).none?
    %i[contact customer_asset organization].each do |assoc|
      record = public_send(assoc)
      errors.add(:"#{assoc}_id", :invalid) if record && record.account_id != account_id
    end
  end
end
