# frozen_string_literal: true

# Plan-Organizador-Sectores F2 · C-OBLIG — una obligación que la empresa atiende por sus clientes (Catálogos ›
# Obligaciones): «Declaración mensual ISR e IVA» cada mes el día 17, «Declaración anual» el 31 de marzo…
#   frequency  monthly · bimonthly · quarterly · annual
#   due_day    día del mes en que vence (si el mes es más corto, el último día)
#   due_month  annual: el mes en que vence; bimonthly/quarterly: el primer mes del ciclo (por omisión enero)
#   preset     la clave de Obligations::Presets de la que nació (se puede editar)
class ObligationType < ApplicationRecord
  FREQUENCIES = %w[monthly bimonthly quarterly annual].freeze
  STEP = { 'monthly' => 1, 'bimonthly' => 2, 'quarterly' => 3, 'annual' => 12 }.freeze

  belongs_to :account
  has_many :obligation_assignments, dependent: :destroy

  validates :name, presence: true, length: { maximum: 120 }, uniqueness: { scope: :account_id, case_sensitive: false }
  validates :frequency, inclusion: { in: FREQUENCIES }
  validates :due_day, numericality: { only_integer: true, greater_than: 0, less_than_or_equal_to: 31 }
  validates :due_month, numericality: { only_integer: true, greater_than: 0, less_than_or_equal_to: 12 }, allow_nil: true
  validates :due_month, presence: true, if: -> { frequency == 'annual' }

  scope :active, -> { where(active: true) }
  scope :ordered, -> { order(:position, :name) }

  # ¿Vence en ese mes? (period 'YYYY-MM')
  def due_in?(period)
    month = Date.strptime(period, '%Y-%m').month
    step = STEP[frequency]
    step == 1 || ((month - (due_month || 1)) % step).zero?
  end

  # El día en que vence en ese mes (el último día si el mes es más corto).
  def due_on(period)
    first = Date.strptime(period, '%Y-%m')
    first.change(day: [due_day, first.end_of_month.day].min)
  end
end
