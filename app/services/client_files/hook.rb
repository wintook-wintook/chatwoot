# frozen_string_literal: true

# Expediente del cliente — cada archivo que se adjunta a un mensaje, una tarea del portal, la bitácora, un reporte, un
# pago o un vencimiento entra a su expediente en segundo plano (config/initializers/client_files.rb lo engancha a
# ActiveStorage::Attachment). Lo demás (avatares, logos, plantillas…) no se toca.
module ClientFiles::Hook
  def self.created(attachment)
    return unless ClientFiles::Indexer.indexed?(attachment)

    ClientFiles::IndexJob.perform_later(attachment.id)
  rescue StandardError => e # nunca tumbar el guardado del archivo
    Rails.logger.warn("[ClientFiles] no se encoló #{attachment.id}: #{e.message}")
  end
end
