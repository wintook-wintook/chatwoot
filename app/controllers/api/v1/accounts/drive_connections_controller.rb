# frozen_string_literal: true

# Google Drive de la empresa (2026-12-11) — Ajustes › Tu empresa › Almacenamiento y archivos.
#   GET    /drive_connection               → { connected, google_email, connected_by, connected_at, picker }
#   POST   /drive_connection               → { url } a Google para autorizar (Administrador)
#   DELETE /drive_connection               → la quita (Administrador); los archivos se quedan en su Drive
#   GET    /drive_connection/picker_token  → { token, api_key, app_id } para «Elegir de Drive» (quien puede subir)
# La autorización regresa por /google_calendar/callback (la misma liga registrada en Google), con su propio estado.
class Api::V1::Accounts::DriveConnectionsController < Api::V1::Accounts::BaseController
  include GoogleConcern

  STATE_PREFIX = 'google_drive::state::'

  before_action :check_admin_authorization?, only: %i[create destroy]

  def show
    connection = Current.account.drive_connection
    render json: (connection ? connection.as_json_for_settings : { connected: false }).merge(picker: GoogleDrive::Picker.configured?)
  end

  def create
    state = SecureRandom.hex(24)
    ::Redis::Alfred.setex("#{STATE_PREFIX}#{state}", { user_id: Current.user.id, account_id: Current.account.id }.to_json, 30.minutes)
    url = google_client.auth_code.authorize_url(redirect_uri: "#{base_url}/google_calendar/callback", scope: DriveConnection::SCOPES.join(' '),
                                                response_type: 'code', prompt: 'consent', access_type: 'offline', state: state)
    render json: { url: url }
  end

  def destroy
    connection = Current.account.drive_connection
    if connection
      revoke(connection.refresh_token.presence || connection.access_token)
      connection.destroy!
    end
    head :ok
  end

  def picker_token
    return render_access_denied unless access_grant.writable?(:clients) || access_grant.case_area_allowed?

    connection = Current.account.drive_connection
    return render json: { message: I18n.t('client_files.errors.drive_needed') }, status: :unprocessable_entity unless connection
    return render json: { message: I18n.t('client_files.errors.picker_off') }, status: :unprocessable_entity unless GoogleDrive::Picker.configured?

    render json: { token: GoogleDrive::Client.new(connection).access_token, api_key: GoogleDrive::Picker.api_key,
                   app_id: GoogleDrive::Picker.app_id }
  rescue GoogleDrive::Client::Error => e
    render json: { message: e.message }, status: :unprocessable_entity
  end

  private

  def revoke(token)
    return if token.blank?

    HTTParty.post('https://oauth2.googleapis.com/revoke', query: { token: token },
                                                          headers: { 'Content-Type' => 'application/x-www-form-urlencoded' })
  rescue StandardError => e
    Rails.logger.error "GoogleDrive revoke: #{e.message}"
  end
end
