# Centro de ayuda · artículos traídos del foro (docs/foro_a_centro_ayuda_plan.md F4, D3).
# Cada noche (config/schedule.yml) revisa el foro de los portales que lo pidieron («Revisar el foro cada noche»).
class PortalForum::NightlyJob < ApplicationJob
  queue_as :scheduled_jobs

  def perform
    Portal.where(archived: false).where("config -> 'forum' ->> 'nightly' = 'true'").find_each do |portal|
      PortalForum::ImportJob.start(portal) if portal.dali_portal? && portal.forum_configured?
    end
  end
end
