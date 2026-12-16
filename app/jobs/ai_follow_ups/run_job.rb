# frozen_string_literal: true

# Seguimiento IA — corre un turno del agente (ver AiFollowUps::Runner).
#   trigger: 'scheduled' (le toca escribir; si aún no le ha escrito, es el primer mensaje) o 'reply'.
#   El Runner revisa adentro del candado que de verdad le toque.
#   Con la campaña de la conversación pausada a mano (TrackingCampaign.silences_conversation?) no escribe: espera a
#   que la reanuden (sigue «active», así que DueJob lo vuelve a intentar y sale en cuanto se reanude).
#   2026-12-16: sin el módulo «Agentes de IA» tampoco escribe (queda «active», en espera); al prenderlo sigue solo.
class AiFollowUps::RunJob < ApplicationJob
  queue_as :default

  def perform(follow_up_id, trigger = 'scheduled')
    follow_up = AiFollowUp.find_by(id: follow_up_id)
    return unless follow_up&.status == 'active'
    return if TrackingCampaign.silences_conversation?(follow_up.conversation_id)
    return unless follow_up.account.capability?(:ai_agents)

    AiFollowUps::Runner.new(follow_up, trigger: trigger).call
  end
end
