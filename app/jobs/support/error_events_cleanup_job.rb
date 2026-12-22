# Agente de soporte · capa ③ (docs/agente_soporte_plan.md F1, D9): borra cada noche lo que le salió en pantalla a los
# usuarios hace más de SupportErrorEvent::RETENTION (14 días).
class Support::ErrorEventsCleanupJob < ApplicationJob
  queue_as :scheduled_jobs

  def perform
    SupportErrorEvent.where('last_at < ?', SupportErrorEvent::RETENTION.ago).in_batches(of: 5000).delete_all
  end
end
