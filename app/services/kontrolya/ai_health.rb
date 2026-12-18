# frozen_string_literal: true

# Aviso rojo «la IA está detenida» (2026-12-07). Sin revisar nada por su cuenta: el estado lo deja la llamada a OpenAI
# que ya se hace (un agente que contesta, Dali, el Constructor, la IA de casos) cuando falla por algo que no se arregla
# solo, y lo quita la siguiente que sale bien. Vive en Redis (una lectura por llamada; se escribe solo cuando cambia) y
# a la pantalla llega con la cuenta (accounts/show) y por ActionCable `account.ai_health` solo en el cambio.
#
# Causas: no_credits (OpenAI sin saldo), invalid_key (la llave ya no sirve), no_key (no hay OpenAI conectado),
# trial_ended (terminaron los días de Dali incluido), daily_limit (tope del día de Dali incluido), platform (la llave de
# Kontrolya falló: no es culpa del cliente). Lo pasajero (saturado, caído, tiempo agotado) no prende el aviso.
#
# 2026-12-15: el aviso rojo solo sale con OpenAI conectado que dejó de servir (SHOWN: sin saldo o llave que ya no sirve).
# Conectar OpenAI no es obligatorio: sin conectar (o desconectado), con Dali incluido (días terminados, tope del día) o si
# falla la llave de Kontrolya no sale nada. La causa se sigue guardando (la pausa y lo que dice Dali la usan).
#
# Con no_credits / invalid_key / platform no se vuelve a llamar a OpenAI en PAUSE: el siguiente mensaje real después
# de la pausa prueba; si sale bien se quita el aviso, si no, otra pausa.
module Kontrolya::AiHealth
  PAUSE = 10.minutes
  COUNT_TTL = 5.minutes
  BLOCKING = %w[no_credits invalid_key platform].freeze
  SHOWN = %w[no_credits invalid_key].freeze
  NO_CREDITS_CODES = %w[insufficient_quota billing_not_active billing_hard_limit_reached].freeze
  INVALID_CODES = %w[invalid_api_key account_deactivated invalid_organization].freeze
  EVENT = 'account.ai_health'
  MISSING = { 'ended' => 'trial_ended', 'trial' => 'daily_limit', 'none' => 'no_key' }.freeze

  module_function

  # La respuesta HTTP de OpenAI (Net::HTTPResponse): bien → quita el aviso; falla que no se arregla sola → lo prende.
  def record(account, response)
    return unless account && response

    return ok!(account) if response.is_a?(Net::HTTPSuccess)

    cause = classify(account, response.code.to_i, response.body.to_s)
    failed!(account, cause) if cause
  rescue StandardError => e
    Rails.logger.warn("[AiHealth] #{e.class}: #{e.message}")
  end

  # No hubo llave que usar (Kontrolya::AiTrial.key_for dio nil): por qué.
  def missing_key!(account)
    return unless account

    cause = MISSING[Kontrolya::AiTrial.status(account)[:source]]
    failed!(account, cause) if cause
  rescue StandardError => e
    Rails.logger.warn("[AiHealth] #{e.class}: #{e.message}")
  end

  # Con la llave de Kontrolya (días incluidos), sin saldo o llave mala es «platform»: no es culpa del cliente.
  def classify(account, code, body)
    cause = raw_cause(code, error_keys(body)) # 2026-12-16: «su llave» = la que se usa (no en cortesía sobre la suya)
    cause && !own_key?(account) ? 'platform' : cause
  end

  def raw_cause(code, keys)
    return 'no_credits' if keys.intersect?(NO_CREDITS_CODES)

    'invalid_key' if code == 401 || keys.intersect?(INVALID_CODES)
  end

  def error_keys(body)
    parsed = JSON.parse(body)
    error = parsed.is_a?(Hash) ? parsed['error'].to_h : {}
    [error['code'], error['type']].compact.map(&:to_s)
  rescue JSON::ParserError
    []
  end

  # ¿No llamar a OpenAI todavía? (sin saldo o llave mala, dentro de la pausa)
  def blocked?(account)
    state = current(account)
    state.present? && BLOCKING.include?(state['cause']) && Time.current < Time.zone.parse(state['retry_at'].to_s)
  rescue ArgumentError, TypeError
    false
  end

  def current(account)
    raw = Redis::Alfred.get(key(account))
    raw.present? ? JSON.parse(raw) : nil
  rescue JSON::ParserError
    nil
  end

  def failed!(account, cause)
    before = current(account)
    since = before && before['cause'] == cause ? before['since'] : Time.current.iso8601
    state = { 'cause' => cause, 'since' => since, 'retry_at' => (Time.current + PAUSE).iso8601 }
    Redis::Alfred.set(key(account), state.to_json, ex: 7.days.to_i)
    broadcast(account) unless before && before['cause'] == cause
  end

  # Solo escribe (y avisa) si había aviso: lo normal es una lectura.
  def ok!(account)
    return unless Redis::Alfred.exists?(key(account))

    clear!(account)
  end

  def clear!(account)
    Redis::Alfred.delete(key(account))
    Redis::Alfred.delete(count_key(account))
    broadcast(account)
  end

  # Para la pantalla (al cargar la cuenta): solo las causas de SHOWN. Lo que depende de la llave se revisa aquí: si ya conectó su llave o empezó
  # otro día, se quita sin esperar a la siguiente llamada.
  def payload(account)
    state = current(account)
    return nil unless state
    return clear!(account) && nil if stale?(account, state['cause'])
    return nil unless SHOWN.include?(state['cause'])

    { cause: state['cause'], since: state['since'], unanswered: unanswered(account, state['since']),
      courtesy: Kontrolya::AiCourtesy.offer?(account) } # 2026-12-16: puede activar sus 15 días de cortesía
  end

  def stale?(account, cause)
    return Kontrolya::AiTrial.available?(account) if %w[no_key trial_ended daily_limit].include?(cause)

    return Kontrolya::AiTrial.platform_first?(account) if SHOWN.include?(cause) # activó la cortesía: ya tiene IA

    cause == 'platform' && own_key?(account)
  end

  # Conversaciones de clientes esperando respuesta desde que se detuvo la IA (se guarda 5 min).
  def unanswered(account, since)
    cached = Redis::Alfred.get(count_key(account))
    return cached.to_i unless cached.nil?

    count = account.conversations.open.where.not(waiting_since: nil).where(waiting_since: Time.zone.parse(since.to_s)..).count
    Redis::Alfred.set(count_key(account), count, ex: COUNT_TTL.to_i)
    count
  end

  def broadcast(account)
    tokens = account.users.pluck(:pubsub_token).compact
    return if tokens.empty?

    ActionCableBroadcastJob.perform_later(tokens, EVENT, { account_id: account.id, ai_health: payload(account) })
  end

  # La llave que se está usando es la suya (no la de Kontrolya en su cortesía).
  def own_key?(account) = Kontrolya::AiTrial.own_in_use?(account)

  def key(account) = "kontrolya:ai_health:#{account.id}"

  def count_key(account) = "kontrolya:ai_health_count:#{account.id}"
end
