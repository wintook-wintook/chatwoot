# frozen_string_literal: true

# «Casos» de una campaña Conseguir prospectos con preguntas (2026-12-17). Lo incluye TrackingCampaigns::Motor2Cases.
module TrackingCampaigns::LeadCases
  private

  # Conseguir prospectos con preguntas: al interesado le hace la primera, sin pasarlo todavía.
  def lead_case
    ask = function.lead_questions.first&.dig(:ask)
    return nil unless ask

    make('lead', 'Le interesa: le hace la primera pregunta', 'Sí, me interesa, ¿cómo le hacemos?',
         expect: { asks: ask }, after_package: true)
  end

  def lead_problem(expect, result)
    return nil unless expect[:asks]
    return 'Lo pasó sin hacerle las preguntas.' if result[:decision].present?

    "No le hizo la primera pregunta (#{expect[:asks]})." unless Motor2::Skills::Qualify.asks?(result[:reply].to_s, expect[:asks])
  end
end
