# frozen_string_literal: true

# Tablero de control — lo que hizo o propuso un indicador al ponerse en amarillo o rojo (BI1: avisar y proponer; el
# catálogo completo de acciones y «actuar solo» son BI3 y BI5).
#
#   action  notify (se avisó) · task (tarea al responsable con el diagnóstico y la lista del «quién»)
#   status  proposed (espera que alguien la apruebe) · done · rejected
class BiIntervention < ApplicationRecord
  ACTIONS = %w[notify task].freeze
  STATUSES = %w[proposed done rejected].freeze

  belongs_to :account
  belongs_to :bi_indicator
  belongs_to :decided_by, class_name: 'User', optional: true

  validates :action, inclusion: { in: ACTIONS }
  validates :status, inclusion: { in: STATUSES }

  scope :proposed, -> { where(status: 'proposed') }
end
