# frozen_string_literal: true

# Reparto: los pedidos que salen un día en un camión (equipo de tu empresa) con su chofer (contacto de tu empresa).
# open → settled (liquidado). El chofer marca entregas y cobros con su liga (/reparto/:token), sin usuario.
class DeliveryRun < ApplicationRecord
  STATUSES = %w[open settled].freeze

  belongs_to :account
  belongs_to :customer_asset, optional: true
  belongs_to :driver, class_name: 'Contact', optional: true
  belongs_to :created_by, class_name: 'User', optional: true
  belongs_to :settled_by, class_name: 'User', optional: true
  has_many :stops, -> { order(:position) }, class_name: 'DeliveryStop', dependent: :destroy, inverse_of: :delivery_run

  validates :run_on, presence: true
  validates :status, inclusion: { in: STATUSES }

  has_secure_token :token

  def open? = status == 'open'
end
