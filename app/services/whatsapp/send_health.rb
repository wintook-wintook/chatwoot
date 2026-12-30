# frozen_string_literal: true

# W1 (docs/dali_terceros_y_correo_plan.md §8): lo que contesta Meta en health_status, en palabras. Dice en qué parte está el freno: el número,
# la plantilla, la cuenta de WhatsApp, la empresa o la app.
#   Whatsapp::SendHealth.new(body).status → :ok | :warn (limitado) | :fail (bloqueado) | nil (no lo dijo)
#   …lines → ['El número: el nombre visible todavía no está aprobado…']   …ours? → solo está bloqueada la app del sistema
class Whatsapp::SendHealth
  STOPPED = %w[LIMITED BLOCKED].freeze
  STATUS = { 'AVAILABLE' => :ok, 'LIMITED' => :warn, 'BLOCKED' => :fail }.freeze
  # Llamadas por SIP: no las usa el sistema ni afectan los mensajes.
  CALLS = /\bSIP\b/
  # Lo que ya se sabe decir en español; lo demás va como lo escribe Meta.
  KNOWN = { /display name has not been approved/i => 'name_not_approved' }.freeze

  # body: { 'health_status' =>, 'code_verification_status' => } del número
  def initialize(body)
    @data = body['health_status'].to_h
    @code = body['code_verification_status']
  end

  def status = STATUS[@data['can_send_message']]
  # La verificación vencida del número va como dato, no como causa.
  def lines = reasons + (@code == 'EXPIRED' ? [I18n.t('whatsapp_health.checks.delivery.code_expired')] : [])
  def reasons = stopped.flat_map { |entity| texts(entity).presence&.map { |text| "#{part(entity)}: #{text}" } || [part(entity)] }
  def summary = { action: action, lines: lines }

  # Se arregla en Meta, salvo que lo bloqueado sea la app del sistema.
  def action = (:open_meta unless status == :ok || ours?)
  def ours? = blocked.any? && blocked.all? { |entity| entity['entity_type'] == 'APP' }

  private

  def entities = Array(@data['entities'])
  def stopped = entities.select { |entity| STOPPED.include?(entity['can_send_message']) }
  def blocked = entities.select { |entity| entity['can_send_message'] == 'BLOCKED' }
  def part(entity) = I18n.t("whatsapp_health.parts.#{entity['entity_type'].to_s.downcase}", default: entity['entity_type'].to_s)

  def texts(entity)
    errors = Array(entity['errors']).reject { |error| error['error_description'].to_s.match?(CALLS) }
                                    .map { |error| [error['error_description'], error['possible_solution']].compact_blank.join(' ') }
    (errors + Array(entity['additional_info'])).map { |text| translate(text.to_s) }
  end

  def translate(text)
    _pattern, key = KNOWN.find { |pattern, _key| text.match?(pattern) }
    key ? I18n.t("whatsapp_health.known.#{key}") : I18n.t('whatsapp_health.meta_says', text: text.squish.truncate(250))
  end
end
