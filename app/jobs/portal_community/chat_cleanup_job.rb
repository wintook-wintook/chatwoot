# Soporte eficiente · E3 (docs/soporte_eficiente_plan.md D13): cada noche borra las pláticas del chat de los Centros de ayuda con
# más de PortalChat::RETENTION (12 meses) sin mensajes. Las que tienen caso no se borran.
class PortalCommunity::ChatCleanupJob < ApplicationJob
  queue_as :scheduled_jobs

  def perform
    deleted = 0
    PortalChat.expired.find_each do |chat|
      # Con el candado se vuelve a revisar: pudo retomarla o levantar un caso mientras tanto.
      chat.with_lock { deleted += 1 if PortalChat.expired.exists?(id: chat.id) && chat.destroy }
    end
    Rails.logger.info("[PortalCommunity::ChatCleanupJob] pláticas borradas: #{deleted}") if deleted.positive?
  end
end
