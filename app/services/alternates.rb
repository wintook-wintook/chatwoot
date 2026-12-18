# frozen_string_literal: true

# Cuentas alternas (2026-12-18): cuentas de práctica o demo que dependen de una cuenta principal
# (accounts.parent_account_id). Sirven para practicar sin tocar la principal, probar cómo ve cada rol y, al
# distribuidor, para tener sus demos.
#
#   - Solo el Administrador de la principal las crea, escoge quién entra (solo usuarios de la principal) y las borra.
#   - Al entrar, cada quien escoge con qué rol (el Administrador de la principal entra como Administrador y también
#     puede cambiar de rol); se usa la misma licencia del usuario.
#   - Topes: 50 contactos, 2 bandejas, 20 envíos de campaña al día, 200 MB, conversaciones que se cierran solas a los
#     30 días y la IA de la principal con tope diario (100 usos de agentes y 50 preguntas a Dali).
#   - Sin uso: aviso a los 30 días y se borra a los 45 (Alternates::SweepJob).
#
# En la alterna, custom_attributes['alternate'] = { created_by, created_at, used_at, warned_at }: así se reconoce aunque
# su principal ya no exista.
module Alternates
  KEY = 'alternate'
  CONTACT_LIMIT = 50
  INBOX_LIMIT = 2
  DAILY_SENDS = 20
  STORAGE_GB = 0.2
  AUTO_RESOLVE_DAYS = 30
  AI_DAILY = 100
  DALI_DAILY = 50
  WARN_AFTER = 30.days
  DELETE_AFTER = 45.days
  ADMIN_ROLE = 'administrator'

  class Error < StandardError; end

  module_function

  def alternate?(account) = account.present? && (account.parent_account_id.present? || account.custom_attributes.to_h.key?(KEY))

  def meta(account) = account.custom_attributes.to_h[KEY].to_h

  # Roles que se pueden escoger al entrar: los de la cuenta (AccessRole::KEYS) y, si en la principal es
  # Administrador, también Administrador.
  def role_keys(principal_admin:) = (principal_admin ? [ADMIN_ROLE] : []) + AccessRole::KEYS

  def principal_admin?(alternate, user)
    parent = alternate.parent_account
    parent.present? && AccountUser.exists?(account_id: parent.id, user_id: user.id, role: :administrator)
  end

  # ¿Ya no se pueden crear contactos? (los que llegan por un mensaje sí entran: el mensaje no se pierde)
  def contacts_full?(account) = alternate?(account) && account.contacts.count >= CONTACT_LIMIT

  # Usos de IA del día en una alterna (kind: :ai agentes y demás · :dali preguntas a Dali). Redis, se borra solo.
  def ai_used(account, kind) = Redis::Alfred.get(ai_key(account, kind)).to_i

  def ai_limit(kind) = kind == :dali ? DALI_DAILY : AI_DAILY

  def ai_available?(account, kind) = ai_used(account, kind) < ai_limit(kind)

  def count_ai!(account, kind)
    key = ai_key(account, kind)
    Redis::Alfred.set(key, 0, nx: true, ex: 2.days.to_i)
    Redis::Alfred.incr(key)
  end

  def ai_key(account, kind) = "kontrolya:alternate_ai:#{kind}:#{account.id}:#{Time.current.to_date.iso8601}"

  # Lo que pinta la franja y lo que usa la pantalla.
  def status(account, user)
    account_user = account.account_users.find_by(user_id: user.id)
    { parent_id: account.parent_account_id, parent_name: account.parent_account&.name,
      role: role_key(account_user), roles: role_keys(principal_admin: principal_admin?(account, user)),
      contacts: account.contacts.count, contact_limit: CONTACT_LIMIT,
      ai_used: ai_used(account, :ai), ai_limit: AI_DAILY, dali_used: ai_used(account, :dali), dali_limit: DALI_DAILY }
  end

  def role_key(account_user)
    return nil unless account_user
    return ADMIN_ROLE if account_user.administrator?

    account_user.access_role&.key || AccessRole::DEFAULT_KEY
  end

  # Marca de uso (para el aviso de 30 días): a lo más una vez por hora.
  def touch!(account)
    data = meta(account)
    last = data['used_at'].present? ? Time.zone.parse(data['used_at'].to_s) : nil
    return if last && last > 1.hour.ago

    data = data.merge('used_at' => Time.current.iso8601).except('warned_at')
    account.update_columns(custom_attributes: account.custom_attributes.to_h.merge(KEY => data)) # rubocop:disable Rails/SkipsModelValidations
  end

  def last_used_at(account)
    data = meta(account)
    value = data['used_at'].presence || data['created_at'].presence
    value ? Time.zone.parse(value.to_s) : account.created_at
  rescue ArgumentError
    account.created_at
  end
end
