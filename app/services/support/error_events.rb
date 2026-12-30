# Agente de soporte · capa ③ (docs/agente_soporte_plan.md F1, D9): guarda el error que le salió a un usuario en la
# API del panel. `reason` es estable para armar la firma del problema (§7):
#   «no se guardó» (RecordInvalid) → <campo>_<error> del modelo: email_taken, phone_number_invalid, name_blank, base…
#   si no → por el estado: not_allowed (401 con sesión = sin permiso), area_denied (403), not_found, conflict,
#   payment_required, rejected (otro 422), server_error (5xx).
#   connection_lost: se cortó la conexión (docs/dali_registros_plan.md L1); lo avisa el navegador, con status 0
# El mismo error de la misma persona en DEDUPE suma en `occurrences`. Nunca truena la petición.
module Support::ErrorEvents
  DEDUPE = 10.minutes
  MESSAGE_MAX = 500
  SERVER_ERROR_MESSAGE = 'Falla interna del sistema'.freeze
  BY_STATUS = { 401 => 'not_allowed', 402 => 'payment_required', 403 => 'area_denied', 404 => 'not_found',
                409 => 'conflict', 422 => 'rejected' }.freeze

  CONNECTION_LOST = 'connection_lost'.freeze
  LOST_MAX = 1.day # lo que puede tardar en avisar
  # Cómo quedó lo que se envió.
  LOST = { 'answered' => 'Lo que enviaste sí llegó y la respuesta quedó guardada.',
           'unanswered' => 'Lo que enviaste sí llegó, pero no se vio la respuesta.',
           'not_sent' => 'Lo que enviaste no llegó.' }.freeze

  module_function

  # event: { account_user:, http_method:, resource:, action:, status:, body:, invalid:, screen:, record_id: }
  def record(**event)
    account_user = event[:account_user]
    status = event[:status].to_i
    return if account_user.nil? || status < 400

    save(account_user, attributes_for(event, status))
  rescue StandardError => e
    Rails.logger.warn("[support] no se guardó el error de pantalla: #{e.class}: #{e.message}")
    nil
  end

  def connection_lost(account_user:, resource:, outcome:, seconds_ago: 0, action: 'create')
    return unless LOST.key?(outcome.to_s)

    attrs = { http_method: 'POST', resource: slug(resource), action: slug(action), status: 0, reason: CONNECTION_LOST, fields: [],
              message: LOST[outcome.to_s], last_at: seconds_ago.to_i.clamp(0, LOST_MAX.to_i).seconds.ago }
    save(account_user, attrs, same: [:message]) # uno que llegó y otro que no, no son lo mismo
  rescue StandardError => e
    Rails.logger.warn("[support] no se guardó el corte de conexión: #{e.class}")
    nil
  end

  def save(account_user, attrs, same: [])
    existing = recent_same(account_user, attrs, same)
    existing ? bump(existing, attrs) : SupportErrorEvent.create!(attrs.merge(account_id: account_user.account_id, user_id: account_user.user_id))
  end

  def attributes_for(event, status)
    fields = fields_from(event[:invalid])
    { http_method: event[:http_method].to_s.upcase, resource: slug(event[:resource]), action: slug(event[:action]),
      status: status, reason: reason_for(fields, status), message: message_for(event[:body], status), fields: fields,
      screen: event[:screen].to_s.first(255).presence, record_id: event[:record_id].presence&.to_i, last_at: Time.current }
  end

  # errors.details del modelo → [{ attribute, error }]; un error con texto propio (errors.add(:base, '…')) → custom.
  def fields_from(details)
    details.to_h.flat_map do |attribute, errors|
      errors.map { |error| { 'attribute' => slug(attribute), 'error' => error[:error].is_a?(Symbol) ? error[:error].to_s : 'custom' } }
    end.uniq
  end

  def reason_for(fields, status)
    return status >= 500 ? 'server_error' : BY_STATUS.fetch(status, "status_#{status}") if fields.empty?

    first = fields.first
    first['attribute'] == 'base' ? 'base' : "#{first['attribute']}_#{first['error']}"
  end

  def message_for(body, status)
    return SERVER_ERROR_MESSAGE if status >= 500

    data = body.is_a?(Hash) ? body : {}
    text = data['message'].presence || data['error'].presence || Array(data['errors']).join(', ').presence
    text.to_s.squish.truncate(MESSAGE_MAX).presence
  end

  def recent_same(account_user, attrs, same)
    SupportErrorEvent.where(account_id: account_user.account_id, user_id: account_user.user_id,
                            **attrs.slice(:resource, :action, :status, :reason, *same))
                     .since(DEDUPE.ago).order(last_at: :desc).first
  end

  def bump(existing, attrs)
    existing.update_columns(occurrences: existing.occurrences + 1, last_at: attrs[:last_at], message: attrs[:message], # rubocop:disable Rails/SkipsModelValidations
                            screen: attrs[:screen] || existing.screen, updated_at: attrs[:last_at])
    existing
  end

  def slug(value) = value.to_s.underscore.gsub(/[^a-z0-9_]/, '_').squeeze('_').delete_prefix('_').delete_suffix('_').presence || 'unknown'
end
