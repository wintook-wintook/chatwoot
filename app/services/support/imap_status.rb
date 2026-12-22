# Agente de soporte · canales (docs/agente_soporte_plan.md F3): la última lectura del buzón de una bandeja de correo y
# su último error. Antes no se guardaba: un correo con la contraseña cambiada dejaba de llegar y solo quedaba en el
# log del servidor (Inboxes::FetchImapEmailsJob). En Redis (la lectura corre cada minuto), 30 días.
#   { 'at', 'ok', 'kind' (auth | connection | ssl | other), 'error', 'emails', 'last_ok_at', 'first_error_at' }
module Support::ImapStatus
  TTL = 30.days
  ERROR_MAX = 300
  AUTH_TEXT = /auth|credential|login|password|contraseña|invalid user|username/i
  CONNECTION_ERRORS = (ExceptionList::IMAP_EXCEPTIONS + [EOFError, Net::IMAP::BadResponseError, Net::IMAP::InvalidResponseError]).freeze

  module_function

  def key(inbox_id) = "support:imap:#{inbox_id}"

  def read(inbox_id)
    raw = Redis::Alfred.get(key(inbox_id))
    raw.present? ? JSON.parse(raw) : nil
  rescue JSON::ParserError
    nil
  end

  def ok!(channel, emails: 0)
    now = Time.current.iso8601
    write(channel, 'at' => now, 'ok' => true, 'emails' => emails.to_i, 'last_ok_at' => now)
  end

  def error!(channel, error)
    previous = read(channel.inbox.id).to_h
    write(channel, previous.slice('last_ok_at').merge(
                     'at' => Time.current.iso8601, 'ok' => false, 'kind' => kind_of(error),
                     'error' => error.message.to_s.squish.truncate(ERROR_MAX),
                     'first_error_at' => previous['ok'] == false ? previous['first_error_at'] : Time.current.iso8601
                   ))
  end

  def kind_of(error)
    return 'auth' if error.is_a?(OAuth2::Error)
    return 'auth' if error.is_a?(Net::IMAP::NoResponseError) && error.message.to_s.match?(AUTH_TEXT)
    return 'ssl' if error.is_a?(OpenSSL::SSL::SSLError)
    return 'connection' if CONNECTION_ERRORS.any? { |klass| error.is_a?(klass) }

    'other'
  end

  def write(channel, data)
    Redis::Alfred.setex(key(channel.inbox.id), data.to_json, TTL.to_i)
  rescue StandardError => e
    Rails.logger.warn("[support] no se guardó la lectura del buzón: #{e.class}")
  end
end
