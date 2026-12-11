# frozen_string_literal: true

# Plan-Encuestas — cuándo se manda sola una encuesta (Surveys::Triggers).
#
#   event        case_closed (resuelto o cerrado; el del taller al entregar) · case_stage (llega a una etapa)
#                · visit_done (se reporta una visita agendada) · event_attended (al cerrar un evento, a quien asistió)
#                · contract_renewal (N días antes de que venza) · conversation_resolved
#                · appointment_held (la cita de un tipo se marcó como hecha; conditions appointment_type_id)
#   conditions   case_type_id · column_id (case_stage) · days_before (contract_renewal) · inbox_id (conversation_resolved)
#   delay_minutes  cuánto esperar después (p. ej. 120 = dos horas después de entregar)
class SurveyTrigger < ApplicationRecord
  EVENTS = %w[case_closed case_stage visit_done event_attended contract_renewal conversation_resolved appointment_held].freeze

  belongs_to :account
  belongs_to :survey

  validates :event, inclusion: { in: EVENTS }
  validates :delay_minutes, numericality: { greater_than_or_equal_to: 0, less_than_or_equal_to: 60 * 24 * 30 }

  before_validation :normalize

  scope :active, -> { where(active: true) }

  def condition(key) = conditions.to_h[key.to_s]

  private

  def normalize
    raw = conditions.to_h.stringify_keys
    self.conditions = { 'case_type_id' => raw['case_type_id'].presence&.to_i, 'column_id' => raw['column_id'].presence&.to_i,
                        'days_before' => raw['days_before'].presence&.to_i&.clamp(1, 180),
                        'inbox_id' => raw['inbox_id'].presence&.to_i,
                        'appointment_type_id' => raw['appointment_type_id'].presence&.to_i }.compact
  end
end
