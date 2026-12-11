# frozen_string_literal: true

# «Elegir de Drive» (2026-12-11): el selector de Google en el navegador necesita una llave de API (GOOGLE_PICKER_API_KEY)
# y el número del proyecto de Google Cloud (GOOGLE_CLOUD_PROJECT_NUMBER). Sin ellas el botón no sale y queda
# «Agregar liga». Con el permiso drive.file, lo que el usuario elige queda accesible para Kontrolya.
module GoogleDrive::Picker
  module_function

  def api_key = GlobalConfigService.load('GOOGLE_PICKER_API_KEY', nil).presence || ENV.fetch('GOOGLE_PICKER_API_KEY', nil).presence
  def app_id = GlobalConfigService.load('GOOGLE_CLOUD_PROJECT_NUMBER', nil).presence || ENV.fetch('GOOGLE_CLOUD_PROJECT_NUMBER', nil).presence
  def configured? = api_key.present? && app_id.present?
end
