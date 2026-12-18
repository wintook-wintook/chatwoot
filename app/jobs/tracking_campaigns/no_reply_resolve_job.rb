# frozen_string_literal: true

# Campañas (2026-12-18): cada hora resuelve las conversaciones de campaña que nunca contestaron (TrackingCampaigns::NoReplyResolve).
class TrackingCampaigns::NoReplyResolveJob < ApplicationJob
  queue_as :scheduled_jobs

  def perform
    resolved = TrackingCampaigns::NoReplyResolve.call
    Rails.logger.info("[NoReplyResolve] #{resolved} conversaciones de campaña sin respuesta resueltas") if resolved.positive?
  end
end
