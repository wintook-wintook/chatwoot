# frozen_string_literal: true

# Tablero de control — lo común de sus controladores: el módulo prendido, quién arma (el Administrador, como el
# Constructor), qué tableros ve cada quien y su contexto (Bi::Context con su zona).
module ControlBoardAccess
  extend ActiveSupport::Concern

  private

  def require_control_board
    return if Current.account.capability?(:control_board)

    render json: { error: I18n.t('bi.errors.module_off') }, status: :forbidden
  end

  def require_board_admin
    return if Current.account_user&.administrator?

    render json: { error: I18n.t('bi.errors.admin_only') }, status: :forbidden
  end

  def bi_ctx
    @bi_ctx ||= Bi::Context.new(account: Current.account, user: current_user, grant: Access::Grant.for(Current.account_user),
                                zone: ActiveSupport::TimeZone[params[:tz].to_s] || Time.zone)
  end

  def visible_board!(id)
    board = Current.account.bi_dashboards.find(id)
    raise ActiveRecord::RecordNotFound unless board.visible_to?(Current.account_user)

    board
  end

  def bi_error(error, status = :unprocessable_entity)
    render json: { error: error.message }, status: status
  end
end
