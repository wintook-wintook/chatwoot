# frozen_string_literal: true

# ¿La IA calla en esta conversación por su campaña? (TrackingCampaign.silences_conversation?)
#   - Pausada a mano (sin paused_reason): ninguna IA contesta; lo atiende una persona. Al reanudarla vuelve a contestar.
#     La pausa por un error de Meta (paused_reason) solo frena los envíos: la plática sigue.
#   - Terminada con «Terminar y que la IA deje de contestar» (brief.ai_off): ya no contesta en sus conversaciones.
# Cuenta el seguimiento vivo de esa campaña y también el que ya terminó sus toques pero sigue en su seguimiento corto
# (Motor 2.0: completed con motor2_state.follow_up, el que Motor2.tracking_for retoma y Motor2::FollowUp revive! si
# contesta): con la campaña pausada no se revive ni contesta. Ese solo cuenta si es el último de la conversación.
#
#   TrackingCampaigns::Silence.conversation?(conversation_id) → true | false
module TrackingCampaigns::Silence
  QUIET_SQL = "(tracking_campaigns.status = 'paused' AND COALESCE(tracking_campaigns.paused_reason, '') = '') OR " \
              "(tracking_campaigns.status = 'finished' AND tracking_campaigns.brief ->> 'ai_off' = 'true')"

  module_function

  def conversation?(conversation_id)
    return false if conversation_id.blank?

    trackings = ContactTracking.where(conversation_id: conversation_id)
    return true if trackings.where(status: TrackingCampaign::LIVE_TRACKING_STATUSES).joins(:tracking_campaign).where(QUIET_SQL).exists?

    resting?(trackings.order(created_at: :desc).first)
  end

  # El último seguimiento de la conversación terminó sus toques y espera en su seguimiento corto.
  def resting?(tracking)
    return false unless tracking&.status == 'completed' && tracking.motor2_state.to_h['follow_up'].present?

    campaign = tracking.tracking_campaign
    campaign.present? && campaign.silenced?
  end
end
