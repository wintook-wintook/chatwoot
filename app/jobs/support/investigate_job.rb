# Investigador de soporte · F7: corre en segundo plano la investigación que alguien del equipo pidió en el caso.
# No se reintenta sola (gastaría otra vez): si falla, queda «stopped» con el motivo y se puede volver a pedir.
class Support::InvestigateJob < ApplicationJob
  queue_as :low
  discard_on ActiveJob::DeserializationError

  def perform(investigation)
    return unless investigation.running?

    Support::Investigator::Run.new(investigation).call
  rescue StandardError => e
    Rails.logger.error("[investigador] ##{investigation.id}: #{e.class}")
    investigation.stop!(Support::Investigator::REASONS.fetch(e.class.name, 'failed'))
  end
end
