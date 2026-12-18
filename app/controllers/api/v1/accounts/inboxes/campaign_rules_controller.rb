# frozen_string_literal: true

# Reglas de envío de campañas de una bandeja (2026-12-15, TrackingCampaigns::SendRules). Las ve quien arma una campaña
# (la pantalla de la campaña nueva las toma al elegir la bandeja); solo el Administrador las cambia.
#   GET   inboxes/:inbox_id/campaign_rules  → { rules: {...}, defaults: {...}, kinds: [...], email: bool }
#   PATCH inboxes/:inbox_id/campaign_rules  { rest_days, rest_all_channels, rest_exempt: [], working_hours, daily_cap, warmup }
class Api::V1::Accounts::Inboxes::CampaignRulesController < Api::V1::Accounts::BaseController
  before_action :set_inbox
  before_action :ensure_administrator, only: :update

  def show
    render json: rules_json
  end

  def update
    TrackingCampaigns::SendRules.save(@inbox, params.permit(*TrackingCampaigns::SendRules::KEYS - ['rest_exempt'], rest_exempt: []))
    render json: rules_json
  end

  private

  def set_inbox
    @inbox = Current.account.inboxes.find(params[:inbox_id])
  end

  def ensure_administrator
    render json: { error: I18n.t('errors.unauthorized') }, status: :unauthorized unless Current.account_user&.administrator?
  end

  def rules_json
    { rules: TrackingCampaigns::SendRules.for(@inbox), defaults: TrackingCampaigns::SendRules.defaults(@inbox),
      kinds: TrackingCampaigns::SendRules::KINDS, email: @inbox.channel_type == 'Channel::Email',
      applies: TrackingCampaigns::SendRules.applies?(@inbox) }
  end
end
