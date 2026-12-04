# == Schema Information
#
# Table name: contract_types
#
#  id                  :bigint           not null, primary key
#  active              :boolean          default(TRUE), not null
#  color               :string           default("#2781F6"), not null
#  custom_fields       :jsonb            not null
#  default_auto_renew  :boolean          default(TRUE), not null
#  default_every       :integer          default(1), not null
#  default_term_months :integer
#  default_unit        :integer          default("month"), not null
#  name                :string           not null
#  position            :integer          default(0), not null
#  created_at          :datetime         not null
#  updated_at          :datetime         not null
#  account_id          :bigint           not null
#
# Indexes
#
#  index_contract_types_on_account_id           (account_id)
#  index_contract_types_on_account_id_and_name  (account_id,name) UNIQUE
#
# Foreign Keys
#
#  fk_rails_...  (account_id => accounts.id)
#
# Plan-Contratos R1 — tipo de contrato de la empresa («Monitoreo», «Iguala de soporte»,
# «Licencia»…): sus valores por omisión para el alta y sus campos propios.
class ContractType < ApplicationRecord
  FIELD_TYPES = %w[text number date].freeze
  # Plan-Organizador-Sectores F1.1 Renovaciones (C-VENCE) y F1.2 Lo incluido (C-BOLSA), en automation:
  #   renewal_days [60, 30, 7]   días antes del fin del plazo para avisar (el mayor = cuándo queda «por renovar»)
  #   renewal_task / renewal_opportunity / renewal_notify   tarea al responsable, oportunidad con cotización y
  #                              mandarle la cotización al cliente (por omisión, las tres)
  #   notice_days                el mayor de renewal_days (lo usa Contract.in_state en SQL)
  #   included { kind: hours|cases|visits, amount, period: month|year }   lo que trae por omisión cada contrato
  RENEWAL_DAYS = [60, 30, 7].freeze
  RENEWAL_FLAGS = %w[renewal_task renewal_opportunity renewal_notify].freeze

  belongs_to :account
  has_many :contracts, dependent: :restrict_with_error

  enum default_unit: { day: 0, week: 1, month: 2, year: 3 }, _prefix: :default

  before_validation :normalize_custom_fields
  before_validation :normalize_automation

  validates :name, presence: true, length: { maximum: 100 }, uniqueness: { scope: :account_id, case_sensitive: false }
  validates :color, format: { with: /\A#\h{6}\z/ }
  validates :default_every, numericality: { only_integer: true, greater_than: 0, less_than_or_equal_to: 365 }
  validates :default_term_months, numericality: { only_integer: true, greater_than: 0, less_than_or_equal_to: 240 },
                                  allow_nil: true
  validate :custom_fields_shape

  scope :active, -> { where(active: true) }
  scope :ordered, -> { order(:position, :name) }

  def renewal_days
    days = Array(automation.to_h['renewal_days']).map(&:to_i).select(&:positive?)
    days.presence || RENEWAL_DAYS
  end

  def notice_days = renewal_days.max

  def renewal?(flag) = automation.to_h.fetch(flag.to_s, true) != false

  def included_defaults = Contracts::Included.normalize(automation.to_h['included'])

  private

  def normalize_automation
    data = automation.to_h.stringify_keys
    data['renewal_days'] = clean_days(data['renewal_days'])
    data['notice_days'] = data['renewal_days'].max
    RENEWAL_FLAGS.each { |flag| data[flag] = ActiveModel::Type::Boolean.new.cast(data.fetch(flag, true)) != false }
    included = Contracts::Included.normalize(data['included'])
    included ? data['included'] = included : data.delete('included')
    self.automation = data
  end

  def clean_days(list)
    days = Array(list).map(&:to_i).select { |d| d.between?(1, 365) }.uniq.sort.last(5).reverse
    days.presence || RENEWAL_DAYS
  end

  # Cada campo trae su etiqueta; la llave sale de ella (y no cambia si ya existía).
  def normalize_custom_fields
    self.custom_fields = Array(custom_fields).filter_map do |field|
      field = field.to_h.stringify_keys
      label = field['label'].to_s.strip
      next if label.blank?

      key = field['key'].presence || label.parameterize(separator: '_')
      { 'key' => key, 'label' => label, 'type' => FIELD_TYPES.include?(field['type']) ? field['type'] : 'text' }
    end
  end

  def custom_fields_shape
    keys = custom_fields.pluck('key')
    errors.add(:custom_fields, 'tiene campos repetidos') if keys.uniq.size != keys.size
    errors.add(:custom_fields, 'admite hasta 20 campos') if keys.size > 20
  end
end
