# Soporte: configuración o código · G0: guarda el error que capturó Support::InternalErrors. No se reintenta ni se captura a
# sí mismo: perder un renglón es mejor que hacer ruido.
class Support::RecordInternalErrorJob < ApplicationJob
  queue_as :low
  self.log_arguments = false
  discard_on(StandardError) { |_job, error| Rails.logger.warn("[support] no se guardó el error interno: #{error.class}") }

  def perform(attrs)
    attrs = attrs.symbolize_keys
    attrs[:account_id] = nil unless Account.exists?(id: attrs[:account_id])
    SupportInternalError.store!(attrs)
  end
end
