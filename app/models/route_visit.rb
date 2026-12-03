# frozen_string_literal: true

# Venta en ruta: la visita de un vendedor a un cliente en un día: pending → ordered (levantó pedido: quote) | no_sale
# (con motivo). Una por vendedor, cliente y día.
class RouteVisit < ApplicationRecord
  STATUSES = %w[pending ordered no_sale].freeze
  NO_SALE_REASONS = %w[closed has_stock not_there no_money other].freeze

  belongs_to :account
  belongs_to :sales_route, optional: true
  belongs_to :user
  belongs_to :contact
  belongs_to :quote, optional: true

  validates :status, inclusion: { in: STATUSES }
end
