# frozen_string_literal: true

# Escalamiento por bandeja: cada 5 minutos (config/schedule.yml). Ver Conversations::Escalation::Runner.
class Conversations::EscalationJob < ApplicationJob
  queue_as :scheduled_jobs

  def perform
    Conversations::Escalation::Runner.new.call
  end
end
