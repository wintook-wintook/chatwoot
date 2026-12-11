# frozen_string_literal: true

# Plan-Encuestas — el caso dispara sus encuestas: al resolverse o cerrarse (case_closed; el del taller al entregarse) y
# al llegar a una etapa (case_stage). Como CaseSurveyRequest: lo que cambió se recuerda en el update (en el commit solo
# se ve el último guardado) y se dispara después del commit.
module SurveyTriggers
  extend ActiveSupport::Concern

  CLOSED = %w[resolved closed].freeze

  included do
    after_update :remember_survey_changes
    after_commit :fire_survey_triggers, on: :update
  end

  private

  def remember_survey_changes
    @survey_closed = true if saved_change_to_status? && closed_for_survey?
    @survey_stage = true if saved_change_to_case_type_column_id? && case_type_column_id.present?
  end

  def closed_for_survey? = try(:workshop?) ? status == 'closed' : CLOSED.include?(status)

  def fire_survey_triggers
    closed = @survey_closed
    stage = @survey_stage
    @survey_closed = @survey_stage = false
    return unless closed || stage

    Surveys::Triggers.fire(:case_closed, self) if closed
    Surveys::Triggers.fire(:case_stage, self) if stage
  end
end
