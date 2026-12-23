# Centro de ayuda · artículos traídos del foro (docs/foro_a_centro_ayuda_plan.md F4).
# «Traer ahora» y la revisión nocturna: corre PortalForum::Importer en segundo plano (≈ 1 s por tema).
# Una sola importación a la vez por portal (candado en Redis); si algo falla antes de terminar, el error queda en
# el resumen de la pantalla.
class PortalForum::ImportJob < ApplicationJob
  queue_as :low

  LOCK_TTL = 3.hours

  def self.lock_key(portal_id) = "portal_forum:import:#{portal_id}"

  def self.running?(portal_id) = Redis::Alfred.get(lock_key(portal_id)).present?

  # Aparta el candado y encola; false si ya hay una corriendo.
  def self.start(portal, force_topic_ids: [])
    return false unless Redis::Alfred.set(lock_key(portal.id), Time.current.iso8601, nx: true, ex: LOCK_TTL.to_i)

    perform_later(portal.id, force_topic_ids.map(&:to_i))
    true
  end

  def perform(portal_id, force_topic_ids = [])
    portal = Portal.find_by(id: portal_id)
    return if portal.nil?

    PortalForum::Importer.new(portal, force_topic_ids: force_topic_ids).call
  rescue PortalForum::Importer::Error, PortalForum::Client::Error => e
    PortalForum::Importer.record_failure(portal, e.message)
  ensure
    Redis::Alfred.delete(self.class.lock_key(portal_id))
  end
end
