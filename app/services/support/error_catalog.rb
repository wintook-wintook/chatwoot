# Agente de soporte (docs/agente_soporte_plan.md F0/F4). Traduce el error que dejó un proveedor en un mensaje que no
# salió (`external_error`) a un hallazgo en palabras sencillas (config/support/error_catalog.yml):
#   Support::ErrorCatalog.translate(provider: 'whatsapp', error: '131047: Re-engagement message')
#   → Support::Finding(code: 'message.whatsapp.131047', status: 'fail', title: 'Pasaron más de 24 horas…', action: …)
#
# Cómo se lee el error:
#   whatsapp → Whatsapp::ErrorTranslator (los dos formatos de Meta); si el código no está en el catálogo, su texto
#              por grupo (ventana de 24 h, pago, plantilla…) sirve de título
#   los demás → JSON {"error":{"code":…}} · «código - mensaje» (Facebook, Instagram, Twilio, SMS) · «código, mensaje»
#              (Telegram) · «código: mensaje»; luego `patterns` por texto cuando el código solo no basta
# Lo que no conoce sale con el texto del proveedor (code …<código> o …unknown) para no esconder nada.
module Support::ErrorCatalog
  PATH = Rails.root.join('config/support/error_catalog.yml')
  CODE_FIRST = /\A\s*(\d+)\s*[-:,]\s*(.*)\z/m
  DETAIL_MAX = 300
  # Tipo de canal → proveedor del catálogo.
  PROVIDERS = { 'whatsapp' => 'whatsapp', 'twilio_sms' => 'twilio' }.freeze

  module_function

  def entries = @entries ||= YAML.safe_load_file(PATH).transform_values(&:freeze).freeze

  # El proveedor del catálogo para una bandeja (todas las de WhatsApp hablan con Meta).
  def provider_for(inbox)
    type = inbox.channel_type.to_s.demodulize.underscore
    PROVIDERS.fetch(type, type)
  end

  def translate(provider:, error:)
    provider = provider.to_s.presence || 'unknown'
    code, said = parse(provider, error)
    entry = code && entries.dig(provider, code.to_s)
    return finding("message.#{provider}.#{code}", entry) if entry

    pattern = pattern_for(provider, error)
    return finding("message.#{provider}.#{pattern['slug']}", pattern) if pattern

    unknown(provider, code, said, error)
  end

  def known?(provider, code) = entries.dig(provider.to_s, code.to_s).present?

  # F20 (A2): ¿volver a mandarlo puede funcionar? Solo lo marcado `retry: true` y lo que falló sin código (p. ej. se cortó
  # la conexión). Lo demás (24 horas, número sin WhatsApp, permiso vencido…) volvería a fallar igual.
  def retryable?(finding_code)
    _, provider, code = finding_code.to_s.split('.', 3)
    entry = entries.dig(provider, code) || Array(entries.dig(provider, 'patterns')).find { |pattern| pattern['slug'] == code }
    code == 'unknown' || entry.to_h['retry'] == true
  end

  # → [código o nil, lo que dijo el proveedor]
  def parse(provider, error)
    raw = error.to_s
    if provider == 'whatsapp'
      meta = Whatsapp::ErrorTranslator.translate(raw)
      return [meta[:code], meta[:title]]
    end

    json_error(raw) || raw.match(CODE_FIRST)&.captures || [nil, raw]
  end

  def json_error(raw)
    return unless raw.lstrip.start_with?('{')

    error = JSON.parse(raw)['error']
    error.is_a?(Hash) ? [error['code'].presence, error['message']] : nil
  rescue JSON::ParserError
    nil
  end

  def pattern_for(provider, error)
    Array(entries.dig(provider, 'patterns')).find { |pattern| error.to_s.match?(Regexp.new(pattern['match'], Regexp::IGNORECASE)) }
  end

  def finding(code, entry)
    Support::Finding.new(code: code, status: 'fail', title: entry['title'], detail: entry['detail'], action: entry['action'],
                         where: entry['where'])
  end

  # Sin traducción: para WhatsApp el texto por grupo del traductor de Meta; para los demás, lo que dijo el proveedor.
  def unknown(provider, code, said, error)
    title = if provider == 'whatsapp'
              I18n.with_locale(:es) do
                Whatsapp::ErrorTranslator.translate(error.to_s)[:text]
              end
            else
              'El proveedor rechazó el mensaje'
            end
    Support::Finding.new(code: "message.#{provider}.#{code || 'unknown'}", status: 'fail', title: title,
                         detail: (said.presence || error).to_s.squish.truncate(DETAIL_MAX).presence)
  end
end
