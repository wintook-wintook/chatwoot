# Bitácora del investigador: qué pidió, si se le permitió y cuánto salió. Nunca guarda lo que leyó. Una vez escrita no se cambia.
class SupportInvestigationStep < ApplicationRecord
  STATUSES = %w[ok denied error].freeze

  belongs_to :support_investigation, inverse_of: :steps

  validates :tool, presence: true
  validates :status, inclusion: { in: STATUSES }

  def readonly? = persisted?
end
