# Agente de soporte · F13 (docs/agente_soporte_plan.md §10.1, D13): bitácora corta de cada automatización, para que
# Dali diga por qué «no hizo nada». Antes no quedaba rastro: si la condición no se cumplía o una acción tronaba, nadie
# se enteraba (las acciones solo iban al rastreador de errores).
#
# Redis, por regla: las últimas KEEP ejecuciones, TTL días (se renueva con cada una). Nunca truena: si Redis falla, la
# automatización sigue igual.
#   record!(rule, conversation, event:, result:, failures: [], error: nil)
#     result: matched (se cumplió y corrió sus acciones) · no_match · invalid (condiciones inválidas) · error
#   read(rule_id) → [{ 'at', 'event', 'conversation_id', 'display_id', 'result', 'failures' => [{ 'action', 'error' }] }]
module Support::AutomationLog
  KEEP = 20
  TTL = 7.days
  ERROR_MAX = 300
  SINCE_KEY = 'support:automation:since'.freeze

  module_function

  def key(rule_id) = "support:automation:#{rule_id}"

  # Desde cuándo hay bitácora (lo de antes no tiene rastro). nil si nunca ha registrado nada.
  def since
    raw = Redis::Alfred.get(SINCE_KEY)
    raw && Time.zone.parse(raw)
  end

  # «en los últimos 7 días» o «desde el 22/12» si la bitácora es más nueva que eso.
  def window_text(zone = Time.zone)
    start = since
    return "en los últimos #{TTL.in_days.to_i} días" if start.nil? || start < TTL.ago

    "desde el #{start.in_time_zone(zone).strftime('%d/%m')} (antes no se registraba)"
  end

  def record!(rule, conversation, **run)
    push(rule.id, { at: Time.current.iso8601, event: run[:event], conversation_id: conversation&.id,
                    display_id: conversation&.display_id, result: run[:result], failures: run[:failures].presence,
                    error: run[:error]&.to_s&.truncate(ERROR_MAX) }.compact)
  rescue StandardError => e
    Rails.logger.warn("[Support::AutomationLog] regla #{rule&.id}: #{e.message}")
  end

  def push(rule_id, entry)
    $alfred.with do |conn| # rubocop:disable Style/GlobalVars
      conn.multi do |tx|
        tx.lpush(key(rule_id), entry.to_json)
        tx.ltrim(key(rule_id), 0, KEEP - 1)
        tx.expire(key(rule_id), TTL.to_i)
        tx.set(SINCE_KEY, Time.current.iso8601, nx: true)
      end
    end
  end

  def read(rule_id)
    Redis::Alfred.lrange(key(rule_id), 0, KEEP - 1).filter_map do |raw|
      JSON.parse(raw)
    rescue JSON::ParserError
      nil
    end
  end
end
