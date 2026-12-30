# Agente de soporte · capa ③ (docs/agente_soporte_plan.md F1, D9): borra cada noche lo que le salió en pantalla a los
# usuarios hace más de SupportErrorEvent::RETENTION (14 días), y los errores internos con su línea (SupportInternalError, G0)
# con el mismo plazo. También los avisos de Meta de hace más de 90 días (WhatsappAccountNotice).
class Support::ErrorEventsCleanupJob < ApplicationJob
  queue_as :scheduled_jobs

  def perform
    SupportErrorEvent.where('last_at < ?', SupportErrorEvent::RETENTION.ago).in_batches(of: 5000).delete_all
    SupportInternalError.where('last_at < ?', SupportInternalError::RETENTION.ago).in_batches(of: 5000).delete_all
    WhatsappAccountNotice.where('occurred_at < ?', WhatsappAccountNotice::RETENTION.ago).in_batches(of: 5000).delete_all
  end
end
