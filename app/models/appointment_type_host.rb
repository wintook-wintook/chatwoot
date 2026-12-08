# frozen_string_literal: true

# Plan-Agenda-Citas — quién atiende un tipo de cita. Módulo: qué servicios hace (vacío = todos) y su peso en el reparto.
class AppointmentTypeHost < ApplicationRecord
  belongs_to :appointment_type
  belongs_to :user

  validates :user_id, uniqueness: { scope: :appointment_type_id }

  before_validation { self.catalog_item_ids = Array(catalog_item_ids).map(&:to_i).select(&:positive?).uniq }

  # ¿Hace estos servicios? (sin lista, hace todos)
  def does?(item_ids) = catalog_item_ids.blank? || Array(item_ids).all? { |id| catalog_item_ids.include?(id.to_i) }
end
