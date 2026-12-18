# frozen_string_literal: true

# Cuentas alternas — los topes que se revisan en distintos lugares.
#
#   Alternates::Limits.inbound { ... }               un contacto que llega por un mensaje entra aunque haya 50
#   Alternates::Limits.inboxes_full?(account)        2 bandejas (sin contar el chat interno ni las pruebas de agentes)
#   Alternates::Limits.sends_wait_until(tracking)    20 envíos de campaña al día por cuenta → mañana
#   Alternates::Limits.dali { ... }                  lo que pasa dentro es una pregunta a Dali (su propio tope)
module Alternates::Limits
  thread_mattr_accessor :inbound_flag, :dali_flag

  module_function

  def inbound
    previous = inbound_flag
    self.inbound_flag = true
    yield
  ensure
    self.inbound_flag = previous
  end

  def inbound? = inbound_flag == true

  def dali
    previous = dali_flag
    self.dali_flag = true
    yield
  ensure
    self.dali_flag = previous
  end

  def dali? = dali_flag == true

  def inboxes_full?(account)
    return false unless account.alternate?

    # el chat interno y «Pruebas de agentes» (AgentDemos::Inbox) no cuentan
    scope = account.inboxes.where.not(channel_type: 'Channel::Internal').where.not(id: AgentDemos::Inbox.id_for(account))
    scope.count >= Alternates::INBOX_LIMIT
  end

  # Cuenta los toques de campaña de hoy en toda la cuenta (las pruebas no cuentan). nil si todavía puede mandar.
  def sends_wait_until(tracking, now: Time.current, zone: nil)
    account = tracking.account
    return nil unless account&.alternate?

    day = zone ? now.in_time_zone(zone).all_day : now.all_day
    sent = ContactTracking.where(account_id: account.id, last_attempt_at: day).where.not(id: tracking.id)
                          .where.not(tracking_campaign_id: nil).count
    sent >= Alternates::DAILY_SENDS ? day.last + 1.second : nil
  end

  # La IA en una alterna (Kontrolya::AiTrial.key_for): ¿le queda de hoy? Lo de agentes se cuenta aquí; la pregunta a
  # Dali se cuenta una vez al llegar (AssistantController), aquí solo se revisa.
  def take_ai!(account)
    return Alternates.ai_available?(account, :dali) if dali?
    return false unless Alternates.ai_available?(account, :ai)

    Alternates.count_ai!(account, :ai)
    true
  end

  # Cuentas alternas: usan la IA de su principal (su llave o su cortesía, con sus días) con un tope diario propio; no
  # tienen cortesía propia (Kontrolya::AiTrial.key_for / available?).
  def ai_key(account, count)
    parent = account.parent_account
    return nil unless parent
    return nil if count && !take_ai!(account)

    Kontrolya::AiTrial.key_for(parent, count: count)
  end

  def ai_available?(account)
    kind = dali? ? :dali : :ai
    account.parent_account.present? && Kontrolya::AiTrial.available?(account.parent_account) && Alternates.ai_available?(account, kind)
  end
end
