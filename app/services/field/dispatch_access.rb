# frozen_string_literal: true

# Plan-Trabajo-Campo R3 — quién reparte el día de los técnicos (Servicio › Agenda de técnicos): el Administrador, o
# quien puede reasignar casos y ve todo (o ve sin cambiar) Servicio o Ventas. También puede ver la ruta en campo de
# cualquier técnico («Ver su ruta» desde la agenda).
module Field::DispatchAccess
  AREAS = %i[service sales].freeze
  FULL_LEVELS = %w[all view].freeze

  module_function

  def allowed?(grant)
    grant.admin? || (grant.can?(:reassign) && AREAS.any? { |area| FULL_LEVELS.include?(grant.level(area)) })
  end
end
