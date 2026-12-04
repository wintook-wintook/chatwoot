# frozen_string_literal: true

# Reparto: la entrega de un pedido. pending → delivered | partial (con nota de lo que no se entregó) | returned.
# collected: lo cobrado; payment_method: cash | transfer | credit (a crédito: pasa a Cobranza).
class DeliveryStop < ApplicationRecord
  STATUSES = %w[pending delivered partial returned].freeze
  PAYMENT_METHODS = %w[cash transfer credit].freeze

  belongs_to :account
  belongs_to :delivery_run
  belongs_to :quote

  validates :status, inclusion: { in: STATUSES }
  validates :payment_method, inclusion: { in: PAYMENT_METHODS }, allow_nil: true

  def done? = status != 'pending'
end
