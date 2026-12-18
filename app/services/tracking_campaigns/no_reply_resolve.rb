# frozen_string_literal: true

# Campañas (2026-12-18) — las conversaciones de una campaña que nunca contestaron se resuelven solas a los N días del
# último mensaje (touches['resolve_days'] de la campaña, «El mensaje y si no contesta»; 3 por omisión, 0 = no). Solo las
# abiertas, sin responsable, todavía con la marca de la campaña («En campaña») y sin ningún mensaje del contacto. Si el
# contacto contesta después, la conversación se reabre como siempre. Lo corre TrackingCampaigns::NoReplyResolveJob.
module TrackingCampaigns::NoReplyResolve
  DEFAULT_DAYS = 3
  MAX_DAYS = 30
  BATCH = 500

  module_function

  def days(campaign)
    value = campaign&.touches.to_h['resolve_days']
    value.nil? ? DEFAULT_DAYS : value.to_i.clamp(0, MAX_DAYS)
  end

  NO_REPLY = 'NOT EXISTS (SELECT 1 FROM messages m WHERE m.conversation_id = conversations.id AND m.message_type = 0)'

  # → cuántas resolvió
  def call(now: Time.current)
    waiting.distinct.pluck(Arel.sql("conversations.additional_attributes->>'ai_campaign'")).sum do |campaign_id|
      resolve_campaign(campaign_id, now)
    end
  end

  # Abiertas, sin responsable, con la marca de campaña y sin ningún mensaje del contacto.
  def waiting
    Conversation.open.where(assignee_id: nil).where("conversations.additional_attributes ? 'ai_campaign'").where(NO_REPLY)
  end

  def resolve_campaign(campaign_id, now)
    campaign = TrackingCampaign.find_by(id: campaign_id)
    days = days(campaign)
    return 0 if days.zero?

    scope = waiting.where("conversations.additional_attributes->>'ai_campaign' = ?", campaign_id.to_s)
                   .where(last_activity_at: ...(now - days.days))
    scope.limit(BATCH).to_a.count { |conversation| resolve!(conversation) }
  end

  def resolve!(conversation)
    conversation.update!(status: :resolved)
    true
  rescue StandardError => e
    Rails.logger.warn("[NoReplyResolve] #{conversation.id}: #{e.message}")
    false
  end
end
