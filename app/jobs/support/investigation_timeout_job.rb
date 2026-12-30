# Dali investiga en la plática · I4 (D6): a los 2 minutos sin respuesta, la plática pasa a una persona. La investigación sigue.
class Support::InvestigationTimeoutJob < ApplicationJob
  queue_as :medium
  discard_on ActiveJob::DeserializationError

  def perform(investigation)
    return if Support::Investigator::Delivery.new(investigation).call(late: investigation.running?)

    self.class.set(wait: Support::Investigator::Delivery::RETRY).perform_later(investigation)
  end
end
