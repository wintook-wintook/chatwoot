# Agente de soporte · F14 (docs/agente_soporte_plan.md §10.1, D15): el último resultado de algo que se consulta afuera
# y antes no dejaba rastro (la conexión al ERP, la hoja de Google en vivo). Como Support::ImapStatus: Redis, TTL días.
#   Support::ResourceStatus.ok!('erp', connection.id)
#   Support::ResourceStatus.error!('erp', connection.id, error, context: 'Saldo por RFC')
#   Support::ResourceStatus.read('erp', id) → { 'last_ok_at', 'last_error_at', 'first_error_at', 'error', 'context' } o nil
# Nunca truena: si Redis falla, lo que se consultaba sigue igual.
module Support::ResourceStatus
  TTL = 30.days
  ERROR_MAX = 300

  module_function

  def key(kind, id) = "support:resource:#{kind}:#{id}"

  def read(kind, id)
    raw = Redis::Alfred.get(key(kind, id))
    raw && JSON.parse(raw)
  rescue StandardError
    nil
  end

  def ok!(kind, id)
    write(kind, id, (read(kind, id) || {}).merge('last_ok_at' => now).except('first_error_at'))
  end

  def error!(kind, id, error, context: nil)
    previous = read(kind, id) || {}
    first = previous['last_error_at'] && previous['first_error_at'] ? previous['first_error_at'] : now
    first = now if previous['last_ok_at'].to_s > previous['last_error_at'].to_s
    write(kind, id, previous.merge('last_error_at' => now, 'first_error_at' => first,
                                   'error' => error.to_s.squish.truncate(ERROR_MAX), 'context' => context).compact)
  end

  def write(kind, id, data)
    Redis::Alfred.setex(key(kind, id), data.to_json, TTL.to_i)
  rescue StandardError => e
    Rails.logger.warn("[Support::ResourceStatus] #{kind} #{id}: #{e.message}")
  end

  def now = Time.current.iso8601
end
