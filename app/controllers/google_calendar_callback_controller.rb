class GoogleCalendarCallbackController < ApplicationController
  include GoogleConcern

  def show
    return drive_callback if ::Redis::Alfred.get(drive_state_key).present? # Google Drive de la empresa (2026-12-11)

    state_payload = ::Redis::Alfred.get("google_calendar::state::#{state_token}")

    redirect_to '/' and return unless state_payload

    payload = JSON.parse(state_payload)
    user = User.find(payload['user_id'])
    account = Account.find(payload['account_id'])

    response = google_client.auth_code.get_token(
      params[:code],
      redirect_uri: "#{base_url}/google_calendar/callback"
    )

    parsed = response.response.parsed
    id_token_data = begin
      JWT.decode(parsed['id_token'], nil, false)[0]
    rescue StandardError
      {}
    end
    google_email = id_token_data['email'] || parsed['email']

    integration = UserCalendarIntegration.find_or_initialize_by(user: user, account: account)
    integration.google_email = google_email
    integration.save! if integration.new_record?

    integration.update_tokens(
      access_token: parsed['access_token'],
      refresh_token: parsed['refresh_token'],
      expires_at: Time.current + parsed['expires_in'].to_i.seconds
    )

    ::Redis::Alfred.delete("google_calendar::state::#{state_token}")

    redirect_to "/app/accounts/#{account.id}/google-calendar?oauth=success"
  rescue StandardError => e
    ChatwootExceptionTracker.new(e).capture_exception
    redirect_to '/'
  end

  private

  def state_token
    params[:state]
  end

  def drive_state_key = "#{Api::V1::Accounts::DriveConnectionsController::STATE_PREFIX}#{state_token}"

  # La misma liga de regreso que el calendario (ya registrada en Google), con su propio estado: guarda el Drive de la
  # cuenta (DriveConnection) y regresa a Ajustes › Tu empresa.
  def drive_callback
    payload = JSON.parse(::Redis::Alfred.get(drive_state_key))
    ::Redis::Alfred.delete(drive_state_key)
    account = Account.find(payload['account_id'])
    parsed = google_client.auth_code.get_token(params[:code], redirect_uri: "#{base_url}/google_calendar/callback").response.parsed
    save_drive(account, payload['user_id'], parsed)
    redirect_to "/app/accounts/#{account.id}/settings/general?drive=connected"
  rescue StandardError => e
    ChatwootExceptionTracker.new(e).capture_exception
    redirect_to '/'
  end

  def save_drive(account, user_id, parsed)
    email = google_email(parsed)
    connection = DriveConnection.find_or_initialize_by(account: account)
    connection.folders = {} if connection.persisted? && connection.google_email != email # otro Drive: otras carpetas
    connection.update!(user_id: user_id, google_email: email)
    connection.update_tokens(access_token: parsed['access_token'], refresh_token: parsed['refresh_token'],
                             expires_at: Time.current + parsed['expires_in'].to_i.seconds)
  end

  def google_email(parsed)
    JWT.decode(parsed['id_token'], nil, false)[0]['email'].presence || parsed['email'].presence || 'Google Drive'
  rescue StandardError
    parsed['email'].presence || 'Google Drive'
  end
end
