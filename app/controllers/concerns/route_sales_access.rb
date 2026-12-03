# frozen_string_literal: true

# Venta en ruta y reparto: capacidad :route_sales prendida y quién puede qué.
#   manager?  administrador o quien ve todo Ventas (Supervisor): flotilla, rutas, repartos, liquidación
#   capturer? además el permiso «Capturar viáticos» (capturista): marca entregas del chofer como respaldo
module RouteSalesAccess
  extend ActiveSupport::Concern

  included do
    include RequiresCapability
    requires_capability :route_sales
  end

  private

  def manager? = access_grant.admin? || access_grant.level(:sales) == 'all'
  def capturer? = manager? || access_grant.can?(:capture_expenses)

  def require_manager
    render_access_denied unless manager?
  end

  def require_capturer
    render_access_denied unless capturer?
  end

  def require_sales
    render_access_denied unless access_grant.allowed?(:sales)
  end

  def parse_date(value, fallback = nil)
    Date.parse(value.to_s)
  rescue ArgumentError
    fallback
  end

  def render_error(error)
    message = error.respond_to?(:record) && error.record ? error.record.errors.full_messages.to_sentence : error.message
    render json: { error: message }, status: :unprocessable_entity
  end
end
