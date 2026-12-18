# frozen_string_literal: true

# Dali incluido al registrarse (2026-12-07): la cuenta que se registra usa la llave de OpenAI de Kontrolya en todo
# (Dali, agentes listos, IA de casos, Seguimiento IA…) mientras no conecte la suya:
#   - solo las cuentas que se registran con la llave ya puesta: AccountBuilder les pone `ai_trial_until`
#     (registro + días); mientras la llave esté vacía, las cuentas nuevas no reciben días;
#   - los días corren desde el registro, la use o no;
#   - tope diario por cuenta (usos de IA: una respuesta de un agente o de Dali cuenta como uno);
#   - en cuanto conecta su llave (Integraciones › OpenAI), se usa siempre la suya.
# La llave, los días y el tope se ponen en Súper Administrador › Configuración › «Dali incluido» (InstallationConfig);
# la llave se guarda cifrada. El Súper Administrador puede darle más días a una cuenta (ficha de la cuenta).
#
#   Kontrolya::AiTrial.key_for(account)    la llave que toca (la suya o la de Kontrolya, y cuenta un uso); nil si no hay
#   Kontrolya::AiTrial.available?(account) ¿tiene IA? (para prender o avisar en pantalla; no cuenta uso)
#   Kontrolya::AiTrial.status(account)     { source: 'own' | 'trial' | 'ended' | 'none', until:, days_left:, used_today:, limit: }
#
# Los Agentes a medida (Motor 1.0) no la usan: siguen con la llave de su cuenta.
#
# 2026-12-16 IA de cortesía, una sola vez por cuenta. En la cuenta (custom_attributes, que el cliente no puede cambiar):
#   ai_trial_used_at   cuándo se usó (si está, o si hay ai_trial_until, ya no se ofrece otra)
#   ai_trial_source    registro (cuenta nueva) | cliente (Integraciones › OpenAI) | super_admin
#   ai_trial_over_own  la activó con su llave conectada que ya no servía: en sus días va primero la de Kontrolya,
#                      hasta que vuelva a guardar su llave (la integración cambia después de activarla).
# El estado, activarla y «Permitir otra» están en Kontrolya::AiCourtesy.
module Kontrolya::AiTrial # rubocop:disable Metrics/ModuleLength -- 2026-12-18: + cuentas alternas (la lógica va en Alternates::Limits)
  KEY = 'KONTROLYA_AI_TRIAL_KEY'
  DAYS = 'KONTROLYA_AI_TRIAL_DAYS'
  LIMIT = 'KONTROLYA_AI_TRIAL_DAILY_LIMIT'
  UNTIL_ATTR = 'ai_trial_until'
  USED_ATTR = 'ai_trial_used_at'
  SOURCE_ATTR = 'ai_trial_source'
  OVER_OWN_ATTR = 'ai_trial_over_own'
  DEFAULT_DAYS = 16 # 2026-12-16: igual que la prueba de los planes (LicensePlan::DEFAULT_TRIAL_DAYS)
  DEFAULT_LIMIT = 300
  ENCRYPTED = 'enc:'

  module_function

  # count: false para lo que se llama muchas veces y cuesta casi nada (embeddings de la base de conocimiento).
  def key_for(account, count: true)
    return nil unless account
    return Alternates::Limits.ai_key(account, count) if account.alternate? # usa la IA de su principal

    own_or_platform_key(account, count)
  end

  def own_or_platform_key(account, count)
    own = own_key(account)
    return own if own && !platform_first?(account)
    return own unless trial_on?(account) && under_limit?(account)

    count!(account) if count
    platform_key
  end

  # Ya: su llave, o la de Kontrolya en sus días y sin pasar el tope de hoy.
  def available?(account)
    return false unless account
    return Alternates::Limits.ai_available?(account) if account.alternate?

    own_key(account).present? || (trial_on?(account) && under_limit?(account))
  end

  def status(account)
    return status(account.parent_account).merge(alternate: true) if account.alternate? && account.parent_account
    return { source: 'own' } if own_in_use?(account)

    ends = trial_until(account)
    return { source: 'none' } unless ends && platform_key
    return { source: 'ended', until: ends.to_date } if Time.current >= ends

    { source: 'trial', until: ends.to_date, days_left: ((ends - Time.current) / 1.day).ceil,
      used_today: used_today(account), limit: daily_limit, paused: !under_limit?(account) }
  end

  def own_key(account) = own_hook(account)&.settings&.dig('api_key').presence

  def own_hook(account) = account.hooks.find_by(app_id: 'openai', status: 'enabled')

  # ¿Se usa su llave? (la tiene y no está en una cortesía que activó porque la suya ya no servía)
  def own_in_use?(account) = own_key(account).present? && !platform_first?(account)

  # Cortesía activada con su llave fallando: va primero la de Kontrolya mientras no vuelva a guardar la suya.
  def platform_first?(account)
    attrs = account.custom_attributes.to_h
    return false unless attrs[OVER_OWN_ATTR] == true && trial_on?(account)

    used_at = parse_time(attrs[USED_ATTR])
    hook = own_hook(account)
    used_at.present? && (hook.nil? || hook.updated_at <= used_at)
  end

  def parse_time(value)
    value.present? ? Time.zone.parse(value.to_s) : nil
  rescue ArgumentError
    nil
  end

  def trial_on?(account)
    ends = trial_until(account)
    ends.present? && Time.current < ends && platform_key.present?
  end

  def trial_until(account) = parse_time(account.custom_attributes.to_h[UNTIL_ATTR])

  # Al registrarse (AccountBuilder): la fecha límite queda en la cuenta, así un cambio de días después no la mueve.
  # Sin llave puesta en el Súper Administrador no hay días incluidos (no le corren días que no puede usar).
  def start!(account)
    return if platform_key.blank?

    ends = (account.created_at || Time.current) + days.days
    account.update!(custom_attributes: account.custom_attributes.to_h.merge(
      UNTIL_ATTR => ends.iso8601, USED_ATTR => Time.current.iso8601, SOURCE_ATTR => 'registro'
    ))
  end

  # Súper Administrador: nueva fecha límite (nil la quita: la cuenta ya no usa la llave de Kontrolya, y la cortesía
  # sigue contando como usada). Si no tenía origen, queda «super_admin».
  def set_until!(account, date)
    attrs = account.custom_attributes.to_h
    used = { USED_ATTR => attrs[USED_ATTR].presence || Time.current.iso8601,
             SOURCE_ATTR => attrs[SOURCE_ATTR].presence || (attrs[UNTIL_ATTR].present? ? 'registro' : 'super_admin') }
    attrs = if date
              attrs.merge(used).merge(UNTIL_ATTR => date.end_of_day.iso8601)
            elsif attrs[UNTIL_ATTR].present?
              attrs.except(UNTIL_ATTR).merge(used)
            else
              attrs
            end
    account.update!(custom_attributes: attrs)
  end

  def days = config(DAYS, DEFAULT_DAYS).to_i.clamp(1, 365)

  def daily_limit = config(LIMIT, DEFAULT_LIMIT).to_i.clamp(1, 100_000)

  def platform_key
    raw = GlobalConfigService.load(KEY, nil).to_s.strip
    return nil if raw.blank?

    raw.start_with?(ENCRYPTED) ? decrypt(raw.delete_prefix(ENCRYPTED)) : raw
  end

  # Para guardar la llave desde el Súper Administrador.
  def encrypt(value) = "#{ENCRYPTED}#{encryptor.encrypt_and_sign(value.to_s.strip)}"

  def decrypt(value)
    encryptor.decrypt_and_verify(value)
  rescue ActiveSupport::MessageEncryptor::InvalidMessage, ActiveSupport::MessageVerifier::InvalidSignature
    nil
  end

  def encryptor
    secret = Rails.application.key_generator.generate_key('kontrolya-ai-trial', ActiveSupport::MessageEncryptor.key_len)
    ActiveSupport::MessageEncryptor.new(secret)
  end

  def used_today(account) = Redis::Alfred.get(counter_key(account)).to_i

  def under_limit?(account) = used_today(account) < daily_limit

  def count!(account)
    key = counter_key(account)
    Redis::Alfred.set(key, 0, nx: true, ex: 2.days.to_i) # el contador del día se borra solo
    Redis::Alfred.incr(key)
  end

  def counter_key(account) = "kontrolya:ai_trial:#{account.id}:#{Time.current.to_date.iso8601}"

  def config(name, default)
    value = GlobalConfigService.load(name, nil)
    value.presence || default
  end
end
