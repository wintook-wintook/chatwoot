# Plan-Organizador-Sectores F1.6 (C-HITOS) — un pago del esquema de cobro de una cotización: anticipo, avance o
# finiquito. Vence al aceptar la cotización, en una fecha o cuando se marque a mano; al vencer se le avisa al cliente
# y entra a Cobranza (un Receivable de fuente «kontrolya»). Quotes::Milestones hace todo eso.
class QuoteMilestone < ApplicationRecord
  DUE_KINDS = %w[on_accept on_date manual].freeze
  STATUSES = %w[pending due paid].freeze

  belongs_to :account
  belongs_to :quote, inverse_of: :milestones
  belongs_to :receivable, optional: true

  validates :label, presence: true, length: { maximum: 120 }
  validates :due_kind, inclusion: { in: DUE_KINDS }
  validates :status, inclusion: { in: STATUSES }
  validates :amount, numericality: { greater_than_or_equal_to: 0 }
  validates :percent, numericality: { greater_than: 0, less_than_or_equal_to: 100 }, allow_nil: true
  validates :due_on, presence: true, if: -> { due_kind == 'on_date' }

  scope :pending, -> { where(status: 'pending') }
  scope :due, -> { where(status: 'due') }

  def pending? = status == 'pending'
  def due? = status == 'due'
  def paid? = status == 'paid'
end
