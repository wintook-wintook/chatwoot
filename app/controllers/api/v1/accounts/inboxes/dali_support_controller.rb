# frozen_string_literal: true

# Dali Soporte por canales · C4 (docs/dali_soporte_canales_plan.md §5) — la pestaña «Dali Soporte» de una bandeja. Solo administradores.
#   GET    inboxes/:inbox_id/dali_support                  → { available: false } si no aplica (DaliChannels::InboxSettings)
#   PATCH  inboxes/:inbox_id/dali_support                  { active }
#   DELETE inboxes/:inbox_id/dali_support/links/:link_id   desvincula a alguien (perdió su teléfono)
class Api::V1::Accounts::Inboxes::DaliSupportController < Api::V1::Accounts::BaseController
  before_action :set_settings, :ensure_administrator
  before_action :ensure_available, except: :show

  def show
    render json: @settings.as_json
  end

  def update
    @settings.switch!(ActiveModel::Type::Boolean.new.cast(params[:active]) == true, Current.user)
    render json: @settings.as_json
  rescue ActiveRecord::RecordInvalid
    render json: { error: 'blocked', settings: DaliChannels::InboxSettings.new(@inbox).as_json }, status: :unprocessable_entity
  end

  def unlink
    @settings.links.find(params[:link_id]).revoke!
    render json: @settings.as_json
  end

  private

  def set_settings
    @inbox = Current.account.inboxes.find(params[:inbox_id])
    @settings = DaliChannels::InboxSettings.new(@inbox)
  end

  def ensure_administrator
    render json: { error: I18n.t('errors.unauthorized') }, status: :unauthorized unless Current.account_user&.administrator?
  end

  def ensure_available
    head :not_found unless @settings.available?
  end
end
