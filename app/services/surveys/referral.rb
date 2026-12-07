# frozen_string_literal: true

# Plan-Encuestas — la liga de referido de un promotor (/opinion/r/:token): firmada con la respuesta, sin tabla aparte.
module Surveys::Referral
  PURPOSE = :survey_referral

  module_function

  def token(response) = verifier.generate(response.id, purpose: PURPOSE, expires_in: 90.days)

  def read(token) = SurveyResponse.find_by(id: verifier.verified(token.to_s, purpose: PURPOSE))

  def verifier = Rails.application.message_verifier(PURPOSE)
end
