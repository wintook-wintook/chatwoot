# frozen_string_literal: true

# Bitácora de un plan de licencia (LicensePlan): quién cambió qué y cuándo. Solo se agrega, no se edita.
class LicensePlanEvent < ApplicationRecord
  belongs_to :license_plan

  validates :summary, presence: true
end
