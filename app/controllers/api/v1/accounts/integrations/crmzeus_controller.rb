# CrmZeus E1 — prueba de conexión con Kontrolya CRM Administrativo desde el servidor (solo Administrador), al dar de alta
# o editar la integración: el navegador no puede llamar directo a un CRMZeus en http desde Wintook en https.
#
#   POST /integrations/crmzeus/test_connection { api_url_base, api_access_token } → { message } o 422 { error }
class Api::V1::Accounts::Integrations::CrmzeusController < Api::V1::Accounts::BaseController
  before_action { authorize(:hook, :create?) }

  def test_connection
    client = Crmzeus::Client.new(base_url: params[:api_url_base], token: params[:api_access_token])
    render json: { message: client.test_connection }
  rescue Crmzeus::Client::Error => e
    render json: { error: e.message }, status: :unprocessable_entity
  end
end
