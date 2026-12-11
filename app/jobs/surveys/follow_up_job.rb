# frozen_string_literal: true

# Plan-Encuestas — cierra el ciclo de una respuesta (Surveys::FollowUp) y le saca temas y tono al comentario.
class Surveys::FollowUpJob < ApplicationJob
  queue_as :low

  def perform(response_id)
    response = SurveyResponse.find_by(id: response_id)
    return unless response

    Surveys::FollowUp.new(response).call
    Surveys::Themes.new(response.account).call([response]) if response.comment.present?
  end
end
