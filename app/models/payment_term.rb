# == Schema Information
#
# Table name: payment_terms
#
#  id                             :bigint           not null, primary key
#  active                         :boolean          default(TRUE), not null
#  early_payment_days             :integer          default(0), not null
#  early_payment_discount_percent :decimal(5, 2)    default(0.0), not null
#  is_default                     :boolean          default(FALSE), not null
#  name                           :string(60)       not null
#  created_at                     :datetime         not null
#  updated_at                     :datetime         not null
#  account_id                     :bigint           not null
#
# Indexes
#
#  index_payment_terms_on_account_and_name  (account_id, lower((name)::text)) UNIQUE
#  index_payment_terms_on_account_id        (account_id)
#
# Foreign Keys
#
#  fk_rails_...  (account_id => accounts.id)
#
# Catálogos › Condiciones de pago — «Contado», «Crédito 30 días»… Se elige una en la cotización (que guarda también
# una copia del nombre: lo ya enviado no cambia si después se renombra; los borradores sí toman el nombre nuevo) y
# el cliente (Organization#payment_term) puede tener la suya. La cotización nueva toma la del cliente o, si no tiene,
# la predeterminada de la cuenta (PaymentTerm.for_client). Una que ya se usa no se borra: se desactiva.
class PaymentTerm < ApplicationRecord
  # Las comunes, para agregarlas con un clic (Catálogos › Condiciones de pago).
  PRESETS = ['Contado', 'Crédito 15 días', 'Crédito 30 días', 'Crédito 60 días', 'Anticipo 50 % y resto contra entrega'].freeze

  belongs_to :account
  has_many :quotes, dependent: :nullify
  has_many :organizations, dependent: :nullify
  # Migración CRM Zeus F1 — parcialidades (p. ej. 50 % a 0 días y 50 % a 30) y pronto pago, como en CRM Zeus.
  has_many :installments, -> { order(:position, :id) }, class_name: 'PaymentTermInstallment', dependent: :destroy,
                                                        inverse_of: :payment_term
  accepts_nested_attributes_for :installments, allow_destroy: true

  before_validation -> { self.name = name.to_s.squish }
  validates :name, presence: true, length: { maximum: 60 }, uniqueness: { scope: :account_id, case_sensitive: false }
  validates :early_payment_discount_percent, numericality: { greater_than_or_equal_to: 0, less_than_or_equal_to: 100 }
  validates :early_payment_days, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validate :installments_add_up
  validate -> { errors.add(:active, 'la predeterminada no se puede desactivar') if is_default? && !active? }
  after_update :rename_drafts, if: :saved_change_to_name?
  after_save :unset_other_defaults, if: -> { saved_change_to_is_default? && is_default? }

  scope :active, -> { where(active: true) }
  scope :ordered, -> { order(Arel.sql('LOWER(name)')) }

  def in_use? = quotes.exists? || organizations.exists?

  def self.default_for(account) = account.payment_terms.active.find_by(is_default: true)

  # La que toma una cotización nueva: la del cliente (si sigue activa) o la predeterminada de la cuenta.
  def self.for_client(account, organization)
    term = organization&.payment_term
    term&.active? && term.account_id == account.id ? term : default_for(account)
  end

  private

  # Con parcialidades, entre todas suman el 100 %.
  def installments_add_up
    kept = installments.reject(&:marked_for_destruction?)
    return if kept.empty? || kept.sum { |i| i.percent.to_d } == 100

    errors.add(:installments, 'deben sumar 100 %')
  end

  def unset_other_defaults
    account.payment_terms.where.not(id: id).where(is_default: true).update_all(is_default: false) # rubocop:disable Rails/SkipsModelValidations
  end

  def rename_drafts
    quotes.draft.update_all(payment_term_name: name, updated_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
  end
end
