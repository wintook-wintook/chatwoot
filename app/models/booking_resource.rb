# frozen_string_literal: true

# Plan-Agenda-Citas (módulo Agenda avanzada) — una cabina, sillón, consultorio o vehículo: una cita que lo necesita no se
# empalma con otra que lo use.
class BookingResource < ApplicationRecord
  belongs_to :account
  has_many :case_meetings, dependent: :nullify

  validates :name, presence: true, length: { maximum: 80 }

  scope :active, -> { where(active: true) }
end
