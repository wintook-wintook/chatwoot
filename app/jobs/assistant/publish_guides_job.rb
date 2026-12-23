# Mejoras del agente de soporte · F6 (docs/mejoras_agente_soporte_plan.md): publica cada noche las guías de Dali en su
# Centro de ayuda. El chat del portal lee SOLO los artículos: sin esto se quedaba con las de hace un mes (54 de 81) si
# nadie corría `rake assistant:guides:publish` al desplegar. Donde no existe el portal no hace nada.
class Assistant::PublishGuidesJob < ApplicationJob
  queue_as :scheduled_jobs

  def perform
    guides = Assistant::Guides.load_files
    # Con una cabecera rota esa guía no se carga y el publicador la archivaría: mejor no tocar nada y avisar.
    broken = Assistant::Guides.broken_files
    return Rails.logger.error("[PublishGuides] cabecera inválida: #{broken.join(', ')}") if broken.any?
    return if guides.empty? || Assistant::GuidePublisher.portal.nil?

    result = Assistant::GuidePublisher.new(guides: guides).call
    Rails.logger.info("[PublishGuides] #{result.to_h.transform_values(&:size)}")
    Rails.logger.error("[PublishGuides] no publicadas: #{result.failed.join(' · ')}") if result.failed.any?
  end
end
