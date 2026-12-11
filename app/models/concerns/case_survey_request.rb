# frozen_string_literal: true

# Plan-Organizador-Sectores F1.5 — al resolverse o cerrarse un caso de servicio se le pide al cliente que califique
# (CaseSurvey, en segundo plano). El estado y la etapa se guardan por separado en la misma transacción: se recuerda
# que cambió el estado (en el commit solo se ve el último guardado), igual que WorkshopOrder.
module CaseSurveyRequest
  extend ActiveSupport::Concern

  included do
    include SurveyTriggers # Plan-Encuestas — las encuestas del módulo al cerrar o al llegar a una etapa
    prepend CaseOrganizationClient # 2026-12-07 — un caso puede ser solo de la organización (sin contacto)
    after_update -> { @survey_status_changed = true }, if: -> { saved_change_to_status? && CaseSurvey::STATUSES.include?(status) }
    after_commit :request_survey, on: :update
  end

  private

  def request_survey
    return unless @survey_status_changed

    @survey_status_changed = false
    return if survey_requested_at || csat_rating || notify_contact.nil?

    CaseSurveys::RequestJob.perform_later(id)
  end
end
