# frozen_string_literal: true

# Cuentas alternas (2026-12-18) — desde la cuenta principal (account_id = la principal):
#   GET    alternate_accounts         las que ve en el selector (el Administrador, todas, con quién entra)
#   POST   alternate_accounts         { name, user_ids }       solo el Administrador
#   PATCH  alternate_accounts/:id     { name, user_ids }       solo el Administrador
#   DELETE alternate_accounts/:id     { confirm_name }         solo el Administrador
class Api::V1::Accounts::AlternateAccountsController < Api::V1::Accounts::BaseController
  before_action :set_manager
  before_action :set_alternate, only: %i[update destroy]

  def index
    render json: { can_manage: @can_manage, confirmed: current_user.confirmed?, alternate_accounts: @manager.list.map { |a| alternate_json(a) },
                   users: @can_manage ? principal_users : [] }
  end

  def create
    alternate = @manager.create!(name: params[:name], user_ids: params[:user_ids])
    render json: { alternate_account: alternate_json(alternate) }
  rescue Alternates::Error, ActiveRecord::RecordInvalid => e
    render json: { error: e.message }, status: :unprocessable_entity
  end

  def update
    @manager.update!(@alternate, name: params[:name], user_ids: params.key?(:user_ids) ? Array(params[:user_ids]) : nil)
    render json: { alternate_account: alternate_json(@alternate.reload) }
  rescue Alternates::Error, ActiveRecord::RecordInvalid => e
    render json: { error: e.message }, status: :unprocessable_entity
  end

  def destroy
    @manager.destroy!(@alternate, confirm_name: params[:confirm_name])
    head :ok
  rescue Alternates::Error => e
    render json: { error: e.message }, status: :unprocessable_entity
  end

  private

  def set_manager
    return render json: { error: I18n.t('alternates.errors.nested') }, status: :unprocessable_entity if Current.account.alternate?

    @manager = Alternates::Manager.new(Current.account, current_user)
    @can_manage = Alternates::Manager.can_manage?(Current.account, current_user)
  end

  def set_alternate
    @alternate = Current.account.alternate_accounts.find(params[:id])
  end

  def alternate_json(alternate)
    { id: alternate.id, name: alternate.name, created_at: alternate.created_at, last_used_at: Alternates.last_used_at(alternate),
      contacts: alternate.contacts.count, contact_limit: Alternates::CONTACT_LIMIT,
      user_ids: alternate.account_users.pluck(:user_id), member: alternate.account_users.exists?(user_id: current_user.id) }
  end

  def principal_users
    users = Current.account.account_users.includes(:user, :access_role).map do |account_user|
      { id: account_user.user_id, name: account_user.user.available_name, email: account_user.user.email,
        role: Alternates.role_key(account_user) }
    end
    users.sort_by { |user| user[:name].to_s.downcase }
  end
end
