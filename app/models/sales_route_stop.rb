# frozen_string_literal: true

# Venta en ruta: un cliente (contacto) de una ruta, en su lugar del recorrido.
class SalesRouteStop < ApplicationRecord
  belongs_to :account
  belongs_to :sales_route
  belongs_to :contact
end
