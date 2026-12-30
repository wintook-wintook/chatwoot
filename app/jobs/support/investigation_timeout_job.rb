# Dali investiga en la plática · I4 (D6): a los 2 minutos sin respuesta, la plática pasa a una persona. La investigación sigue.
class Support::InvestigationTimeoutJob < ApplicationJob
  queue_as :medium
  discard_on ActiveJob::DeserializationError

  def perform(investigation) = Support::Investigator::Delivery.new(investigation).call(late: investigation.running?)
end
