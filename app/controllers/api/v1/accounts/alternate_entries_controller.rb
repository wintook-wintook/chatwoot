# frozen_string_literal: true

# Cuentas alternas (2026-12-18) — dentro de la alterna (account_id = la alterna):
#   GET  alternate_entry            lo que pinta la franja (principal, rol, contactos, IA de hoy)
#   POST alternate_entry { role }   entra (o cambia) con ese rol
class Api::V1::Accounts::AlternateEntriesController < Api::V1::Accounts::BaseController
  before_action :ensure_alternate

  def show
    Alternates.touch!(Current.account)
    render json: Alternates.status(Current.account, current_user)
  end

  def create
    Alternates::Membership.enter!(Current.account, current_user, params[:role])
    render json: Alternates.status(Current.account.reload, current_user)
  rescue Alternates::Error, ActiveRecord::RecordInvalid => e
    render json: { error: e.message }, status: :unprocessable_entity
  end

  private

  def ensure_alternate
    render json: { alternate: false }, status: :not_found unless Current.account.alternate?
  end
end
