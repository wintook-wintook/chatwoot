# frozen_string_literal: true

# Súper Administrador › Planes (2026-12-16): un plan de licencia (p. ej. «Max», «Humano N1», «Cortesía socio»).
#
# Reglas:
#   - Nunca se borra: se descontinúa (ya no se asigna a cuentas nuevas) y quien lo tiene lo conserva.
#   - La clave se arma del nombre al crearlo y ya no cambia (las cuentas quedarán ligadas a ella).
#   - Se puede editar; agregar módulos o usuarios aplicará a todas sus cuentas (la cuenta leerá su plan del catálogo).
#   - Solo un plan es el «Plan para cuentas nuevas».
#   - La base siempre va incluida; `modules` son las claves de config/kontrolya/modules.yml.
# Etapa 1: solo el catálogo, todavía no se asigna a las cuentas. Cada cambio queda en LicensePlanEvent (bitácora).
class LicensePlan < ApplicationRecord
  STATUSES = %w[on_sale discontinued].freeze
  PERIODS = %w[monthly yearly].freeze
  LIMIT_KEYS = %w[inboxes storage_gb chat_file_mb].freeze
  DEFAULT_TRIAL_DAYS = 16

  belongs_to :next_plan, class_name: 'LicensePlan', optional: true
  has_many :events, -> { order(created_at: :desc, id: :desc) }, class_name: 'LicensePlanEvent', dependent: :destroy,
                                                                inverse_of: :license_plan

  attr_readonly :key

  before_validation :fill_key, on: :create
  before_validation :normalize
  before_destroy { throw :abort } # un plan no se borra: se descontinúa

  validates :name, presence: true, length: { maximum: 80 }
  validates :key, presence: true, uniqueness: true, format: { with: /\A[a-z0-9_]+\z/ }
  validates :status, inclusion: { in: STATUSES }
  validates :period, inclusion: { in: PERIODS }
  validates :users_included, numericality: { only_integer: true, greater_than: 0 }
  validates :trial_days, numericality: { only_integer: true, greater_than_or_equal_to: 0, less_than_or_equal_to: 365 }
  validates :price_cents, numericality: { only_integer: true, greater_than_or_equal_to: 0 }, allow_nil: true
  validate :next_plan_not_self
  validate :offer_dates

  scope :on_sale, -> { where(status: 'on_sale') }
  scope :ordered, -> { order(Arel.sql("CASE WHEN status = 'on_sale' THEN 0 ELSE 1 END"), :name) }

  # Al marcar uno como «Plan para cuentas nuevas», se le quita al que lo tenía.
  def self.default_for_new = find_by(default_for_new: true)

  # Módulos que no están en ningún plan (p. ej. uno nuevo): para el aviso de la lista.
  def self.modules_without_plan = Kontrolya::Modules.keys - pluck(:modules).flatten.uniq

  def self.module_name(key) = Kontrolya::Modules::CATALOG.dig(key.to_s, 'name') || key.to_s

  # «Encuestas, Taller y Despacho contable»
  def self.module_list(keys) = keys.map { |k| module_name(k) }.to_sentence(two_words_connector: ' y ', last_word_connector: ' y ')

  def on_sale? = status == 'on_sale'

  def discontinued? = status == 'discontinued'

  def module_names = modules.map { |key| self.class.module_name(key) }

  def price
    return nil if free || price_cents.nil?

    price_cents / 100.0
  end

  # Guardar quitándole «para cuentas nuevas» al que lo tenía, en una sola transacción.
  def save_with_default!
    transaction do
      self.class.where(default_for_new: true).where.not(id: id).update_all(default_for_new: false) if default_for_new # rubocop:disable Rails/SkipsModelValidations
      save!
    end
  end

  # «Duplicar como nuevo plan»: lo mismo, a la venta, sin ser el de cuentas nuevas y con su propia clave.
  def duplicate(name)
    attrs = attributes.except('id', 'key', 'created_at', 'updated_at', 'default_for_new', 'status')
    self.class.new(attrs.merge('name' => name, 'status' => 'on_sale', 'default_for_new' => false))
  end

  private

  def fill_key
    return if key.present?

    base = name.to_s.parameterize(separator: '_').presence || 'plan'
    candidate = base
    n = 1
    candidate = "#{base}_#{n += 1}" while self.class.exists?(key: candidate)
    self.key = candidate
  end

  def normalize
    self.name = name.to_s.squish
    self.modules = Kontrolya::Modules.keys & Array(modules).map(&:to_s) # en el orden del catálogo
    self.limits = clean_limits
    self.price_cents = nil if free
    self.default_for_new = false if discontinued?
  end

  def clean_limits = limits.to_h.slice(*LIMIT_KEYS).transform_values { |v| v.to_s.strip }.compact_blank.transform_values(&:to_i)

  def next_plan_not_self
    errors.add(:next_plan, 'no puede ser el mismo plan') if next_plan_id.present? && next_plan_id == id
  end

  def offer_dates
    return unless offer_from && offer_until && offer_until < offer_from

    errors.add(:offer_until, 'debe ser después de «desde»')
  end
end
