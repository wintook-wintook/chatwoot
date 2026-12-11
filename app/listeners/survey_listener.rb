# frozen_string_literal: true

# Plan-Encuestas — la conversación resuelta manda las encuestas con ese disparador (si el módulo está prendido).
class SurveyListener < BaseListener
  include Singleton

  def conversation_resolved(event)
    conversation, _account = extract_conversation_and_account(event)
    Surveys::Triggers.fire(:conversation_resolved, conversation)
  rescue StandardError => e
    Rails.logger.error("[SurveyListener] #{e.class}: #{e.message}")
  end
end
