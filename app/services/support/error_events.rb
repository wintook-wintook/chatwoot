# Agente de soporte · capa ③ (docs/agente_soporte_plan.md F1, D9): guarda el error que le salió a un usuario en la
# API del panel. `reason` es estable para armar la firma del problema (§7):
#   «no se guardó» (RecordInvalid) → <campo>_<error> del modelo: email_taken, phone_number_invalid, name_blank, base…
#   si no → por el estado: not_allowed (401 con sesión = sin permiso), area_denied (403), not_found, conflict,
#   payment_required, rejected (otro 422), server_error (5xx).
# El mismo error de la misma persona en DEDUPE suma en `occurrences`. Nunca truena la petición.
module Support::ErrorEvents
  DEDUPE = 10.minutes
  MESSAGE_MAX = 500
  SERVER_ERROR_MESSAGE = 'Falla interna del sistema'.freeze
  BY_STATUS = { 401 => 'not_allowed', 402 => 'payment_required', 403 => 'area_denied', 404 => 'not_found',
                409 => 'conflict', 422 => 'rejected' }.freeze

  module_function

  # event: { account_user:, http_method:, resource:, action:, status:, body:, invalid:, screen:, record_id: }
  def record(**event)
    account_user = event[:account_user]
    status = event[:status].to_i
    return if account_user.nil? || status < 400

    attrs = attributes_for(event, status)
    existing = recent_same(account_user, attrs)
    existing ? bump(existing, attrs) : SupportErrorEvent.create!(attrs.merge(account_id: account_user.account_id, user_id: account_user.user_id))
  rescue StandardError => e
    Rails.logger.warn("[support] no se guardó el error de pantalla: #{e.class}: #{e.message}")
    nil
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

  def recent_same(account_user, attrs)
    SupportErrorEvent.where(account_id: account_user.account_id, user_id: account_user.user_id,
                            **attrs.slice(:resource, :action, :status, :reason))
                     .since(DEDUPE.ago).order(last_at: :desc).first
  end

  def bump(existing, attrs)
    existing.update_columns(occurrences: existing.occurrences + 1, last_at: attrs[:last_at], message: attrs[:message], # rubocop:disable Rails/SkipsModelValidations
                            screen: attrs[:screen] || existing.screen, updated_at: attrs[:last_at])
    existing
  end

  def slug(value) = value.to_s.underscore.gsub(/[^a-z0-9_]/, '_').squeeze('_').delete_prefix('_').delete_suffix('_').presence || 'unknown'
end
