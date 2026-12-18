# frozen_string_literal: true

# IA de cortesía (2026-12-16): una sola vez por cuenta, días con la llave de OpenAI de Kontrolya (Kontrolya::AiTrial).
# Se guarda en la cuenta (custom_attributes, que el cliente no puede cambiar desde su lado):
#   ai_trial_until     hasta cuándo (la misma fecha de «Dali incluido»)
#   ai_trial_used_at   cuándo se usó: con esta fecha, o con ai_trial_until (cuentas de antes), ya no se ofrece otra
#   ai_trial_source    registro (cuenta nueva) | cliente (Integraciones › OpenAI) | super_admin
#   ai_trial_over_own  la activó con su llave conectada que ya no servía (ver AiTrial.platform_first?)
#
#   Kontrolya::AiCourtesy.courtesy(account)     { state: 'own' | 'active' | 'used' | 'available', source:, until:, ... }
#   Kontrolya::AiCourtesy.activate!(account)    el Administrador la activa (una vez); AlreadyUsed / NoPlatformKey
#   Kontrolya::AiCourtesy.allow_again!(account) Súper Administrador: «Permitir otra cortesía»
module Kontrolya::AiCourtesy
  class AlreadyUsed < StandardError; end
  class NoPlatformKey < StandardError; end

  TRIAL = Kontrolya::AiTrial

  module_function

  # ¿Ya usó su cortesía? (las cuentas que ya tuvieron días antes de 2026-12-16 cuentan como usada)
  def used?(account)
    attrs = account.custom_attributes.to_h
    attrs[TRIAL::USED_ATTR].present? || attrs[TRIAL::UNTIL_ATTR].present?
  end

  # ¿Se le ofrece el botón? No la ha usado, hay llave de Kontrolya y no tiene IA propia que sirva.
  def offer?(account)
    return false if account.alternate? # usa la de su principal (Kontrolya::AiTrial.alternate_key)
    return false if used?(account) || TRIAL.platform_key.blank?

    TRIAL.own_key(account).blank? || own_failing?(account)
  end

  # Su OpenAI conectado dejó de servir (sin saldo o llave mala: el aviso rojo).
  def own_failing?(account)
    Kontrolya::AiHealth::SHOWN.include?(Kontrolya::AiHealth.current(account).to_h['cause'])
  end

  def courtesy(account)
    return courtesy(account.parent_account).merge(offer: false, alternate: true) if account.alternate? && account.parent_account

    ends = TRIAL.trial_until(account)
    state = state(account, ends)
    base = info(account, ends).merge(state: state)
    return base unless state == 'active'

    base.merge(days_left: ((ends - Time.current) / 1.day).ceil, used_today: TRIAL.used_today(account),
               limit: TRIAL.daily_limit, paused: !TRIAL.under_limit?(account), over_own: TRIAL.platform_first?(account))
  end

  def info(account, ends)
    attrs = account.custom_attributes.to_h
    { source: attrs[TRIAL::SOURCE_ATTR].presence || (ends ? 'registro' : nil), used_at: TRIAL.parse_time(attrs[TRIAL::USED_ATTR]),
      until: ends&.to_date, days: TRIAL.days, key_missing: TRIAL.platform_key.blank?, offer: offer?(account) }
  end

  def state(account, ends)
    return 'own' if TRIAL.own_in_use?(account) && !own_failing?(account)
    return 'active' if ends && Time.current < ends

    used?(account) ? 'used' : 'available'
  end

  # El Administrador de la cuenta la activa desde Integraciones › OpenAI. Una sola vez (bloqueo de la fila contra doble clic).
  def activate!(account)
    raise NoPlatformKey if TRIAL.platform_key.blank?

    account.with_lock do
      raise AlreadyUsed if used?(account) || account.alternate?

      now = Time.current
      account.update!(custom_attributes: account.custom_attributes.to_h.merge(
        TRIAL::UNTIL_ATTR => (now + TRIAL.days.days).iso8601, TRIAL::USED_ATTR => now.iso8601,
        TRIAL::SOURCE_ATTR => 'cliente', TRIAL::OVER_OWN_ATTR => TRIAL.own_key(account).present?
      ))
    end
    Kontrolya::AiHealth.clear!(account) # el aviso rojo se quita: ya tiene IA
    courtesy(account)
  end

  # Súper Administrador: «Permitir otra cortesía» (el botón vuelve a salir en su Integración).
  def allow_again!(account)
    keys = [TRIAL::UNTIL_ATTR, TRIAL::USED_ATTR, TRIAL::SOURCE_ATTR, TRIAL::OVER_OWN_ATTR]
    account.update!(custom_attributes: account.custom_attributes.to_h.except(*keys))
  end
end
