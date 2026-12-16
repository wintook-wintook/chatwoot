# IA de cortesía (2026-12-16): una sola vez por cuenta, el Administrador activa N días de la llave de OpenAI de Kontrolya
# desde Integraciones › OpenAI (Kontrolya::AiCourtesy). La marca de «ya usada» queda en la cuenta y solo el Súper
# Administrador la puede quitar.
#
#   GET  /ai_courtesy   estado: own | active | used | available, días, hasta, ¿se ofrece el botón?
#   POST /ai_courtesy   la activa (409 si ya la usó, 422 si falta la llave de Kontrolya)
class Api::V1::Accounts::AiCourtesyController < Api::V1::Accounts::BaseController
  before_action :check_admin

  def show
    render json: Kontrolya::AiCourtesy.courtesy(Current.account)
  end

  def create
    render json: Kontrolya::AiCourtesy.activate!(Current.account)
  rescue Kontrolya::AiCourtesy::AlreadyUsed
    render json: { error: I18n.t('ai_courtesy.already_used') }, status: :conflict
  rescue Kontrolya::AiCourtesy::NoPlatformKey
    render json: { error: I18n.t('ai_courtesy.not_available') }, status: :unprocessable_entity
  end

  private

  def check_admin
    render_access_denied unless Current.account_user&.administrator?
  end
end
