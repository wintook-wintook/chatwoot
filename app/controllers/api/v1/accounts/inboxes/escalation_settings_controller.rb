# frozen_string_literal: true

# Escalamiento por bandeja (2026-12-08) — la pestaña «Escalamiento» de una bandeja. Solo administradores.
#   GET   inboxes/:inbox_id/escalation_settings  → { settings: {...}, defaults: {...} }
#   PATCH inboxes/:inbox_id/escalation_settings  { enabled, level1_minutes, level2_minutes, target_type, target_id,
#                                                  reassign }  (Conversations::Escalation::Settings)
class Api::V1::Accounts::Inboxes::EscalationSettingsController < Api::V1::Accounts::BaseController
  before_action :set_inbox, :ensure_administrator

  def show
    render json: settings_json
  end

  def update
    error = Conversations::Escalation::Settings.save(@inbox, params.permit(*Conversations::Escalation::Settings::KEYS))
    return render(json: { error: error }, status: :unprocessable_entity) if error

    render json: settings_json
  end

  private

  def set_inbox
    @inbox = Current.account.inboxes.find(params[:inbox_id])
  end

  def ensure_administrator
    render json: { error: I18n.t('errors.unauthorized') }, status: :unauthorized unless Current.account_user&.administrator?
  end

  def settings_json
    { settings: Conversations::Escalation::Settings.for(@inbox), defaults: Conversations::Escalation::Settings.defaults(@inbox) }
  end
end
