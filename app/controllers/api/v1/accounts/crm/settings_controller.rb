# CrmZeus Q3.1 — parámetros de CrmZeus de la cuenta.
#
#   GET   /crm/settings   (quien tiene Ventas)
#   PATCH /crm/settings { settings: { require_delivery_date, show_article_notes, show_kit_components,
#                                     external_db_connection_id } }   (solo Administrador)
# S0: `erp_connections` = las conexiones ERP de la cuenta que sirven para sincronizar (sin credenciales).
class Api::V1::Accounts::Crm::SettingsController < Api::V1::Accounts::Crm::BaseController
  before_action :check_admin_access, only: :update

  def show
    render json: payload
  end

  def update
    return render_errors(setting) unless setting.update(settings_params)

    render json: payload
  end

  private

  def setting
    @setting ||= CrmSetting.for_account(Current.account)
  end

  def settings_params
    params.require(:settings).permit(:require_delivery_date, :show_article_notes, :show_kit_components,
                                     :external_db_connection_id)
  end

  def payload
    connections = Current.account.external_db_connections.where(erp_type: CrmSetting::SYNC_ERP_TYPES).order(:name)
    { settings: setting.as_crm_json, erp_connections: connections.map { |item| CrmSetting.connection_json(item) } }
  end
end
