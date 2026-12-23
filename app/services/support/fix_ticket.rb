# Agente de soporte · F19 (docs/agente_soporte_plan.md §10.2): la ficha de un solo uso del botón «Arreglar». El botón no
# lleva qué cambiar; lleva esta ficha. Lo que se aplica es lo que el servidor guardó al revisar (Redis, 10 min), ligado a
# la persona, la cuenta y la sesión de soporte; se gasta al usarla.
#   token = Support::FixTicket.issue!(account:, user:, fix: { 'key', 'params' }, finding_code:, session_id:)
#   Support::FixTicket.take!(token, account:, user:) → { 'key', 'params', 'finding_code', 'session_id' } o nil
module Support::FixTicket
  TTL = 10.minutes

  module_function

  def key(token) = "support:fix:#{token}"

  def issue!(account:, user:, fix:, finding_code: nil, session_id: nil)
    token = SecureRandom.urlsafe_base64(18)
    data = { 'account_id' => account.id, 'user_id' => user.id, 'key' => fix['key'], 'params' => fix['params'].to_h,
             'finding_code' => finding_code, 'session_id' => session_id, 'source' => fix['source'].presence || 'panel' }
    Redis::Alfred.setex(key(token), data.to_json, TTL.to_i)
    token
  end

  # Se lee y se borra de una vez: una ficha no sirve dos veces, ni a otra persona ni en otra cuenta.
  def take!(token, account:, user:)
    return if token.to_s.blank?

    # GET + DEL en una transacción (Redis::Namespace no le pone el prefijo a GETDEL).
    raw, = $alfred.with { |conn| conn.multi { |tx| [tx.get(key(token)), tx.del(key(token))] } } # rubocop:disable Style/GlobalVars
    data = raw && JSON.parse(raw)
    data if data && data['account_id'] == account.id && data['user_id'] == user.id
  end
end
