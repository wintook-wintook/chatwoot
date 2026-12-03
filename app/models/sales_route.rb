# frozen_string_literal: true

# Venta en ruta: una ruta de visita (p. ej. «Ruta Norte»): su vendedor, los días que se recorre (0 domingo … 6 sábado)
# y sus clientes en orden (SalesRouteStop).
class SalesRoute < ApplicationRecord
  belongs_to :account
  belongs_to :user, optional: true
  has_many :stops, -> { order(:position) }, class_name: 'SalesRouteStop', dependent: :destroy, inverse_of: :sales_route

  validates :name, presence: true

  scope :active, -> { where(active: true) }

  def runs_on?(date) = weekdays.map(&:to_i).include?(date.wday)
end
