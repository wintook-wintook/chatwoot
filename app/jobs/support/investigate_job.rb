# Investigador de soporte · F7: corre en segundo plano la investigación que alguien del equipo pidió en el caso.
# Si salió de una plática, al terminar (bien o mal) se le contesta ahí (I4).
# No se reintenta sola (gastaría otra vez): si falla, queda «stopped» con el motivo y se puede volver a pedir.
class Support::InvestigateJob < ApplicationJob
  queue_as :low
  discard_on ActiveJob::DeserializationError

  def perform(investigation)
    investigate(investigation) if investigation.running?
    return if !investigation.from_chat? || Support::Investigator::Delivery.new(investigation).call

    self.class.set(queue: :medium, wait: Support::Investigator::Delivery::RETRY).perform_later(investigation)
  end

  private

  def investigate(investigation)
    Support::Investigator::Run.new(investigation).call
  rescue StandardError => e
    Rails.logger.error("[investigador] ##{investigation.id}: #{e.class}")
    investigation.stop!(Support::Investigator::REASONS.fetch(e.class.name, 'failed'))
  end
end
