# frozen_string_literal: true

# ================================================================================
# POST /api/v1/accounts/:account_id/tracking_campaigns/:id/pause — botón «Pausar campaña»
# ================================================================================
# Pausa a mano (sin motivo) una campaña Programada o En curso (ver TrackingCampaigns::Pause):
# no entra nadie, cada seguimiento se detiene al llegar su turno y ninguna IA contesta en sus
# conversaciones (ni el seguimiento corto del Motor 2.0): los mensajes los atiende el equipo
# (TrackingCampaign.silences_conversation?). Se reanuda con ResumesController y la IA vuelve a contestar.
# 200: { campaign_id:, status: } · 422: { error: }
# ================================================================================
class Api::V1::Accounts::TrackingCampaigns::PausesController < Api::V1::Accounts::BaseController
  def create
    campaign = Current.account.tracking_campaigns.find(params[:id])
    return render json: { error: 'Solo se pausa una campaña Programada o En curso.' }, status: :unprocessable_entity unless
      ::TrackingCampaigns::Pause.new(campaign).perform

    render json: { campaign_id: campaign.id, status: campaign.reload.status }
  end
end
