# Agente de soporte (docs/agente_soporte_plan.md F0). Traduce el error de un proveedor a un hallazgo en palabras
# sencillas (config/support/error_catalog.yml):
#   Support::ErrorCatalog.translate(provider: 'whatsapp_cloud', error: '(#131047) Re-engagement message')
#   → Support::Finding(code: 'message.whatsapp_cloud.131047', status: 'fail', title: 'Pasaron más de 24 horas…', …)
# Lo que no está en el catálogo sale con el texto del proveedor (code …unknown) para no esconder nada.
module Support::ErrorCatalog
  PATH = Rails.root.join('config/support/error_catalog.yml')
  CODE_IN_TEXT = /\(#(\d+)\)|\bcode[":\s=]+(\d+)|\A(\d{2,6})\b/i
  DETAIL_MAX = 300

  module_function

  def entries = @entries ||= YAML.safe_load_file(PATH).transform_values(&:freeze).freeze

  # error: el texto guardado (external_error) o un código suelto.
  def translate(provider:, error:)
    provider = provider.to_s.presence || 'unknown'
    code = code_in(error)
    entry = code && entries.dig(provider, code)
    return known(provider, code, entry) if entry

    unknown(provider, code, error)
  end

  def known?(provider, code) = entries.dig(provider.to_s, code.to_s).present?

  def code_in(error)
    match = error.to_s.match(CODE_IN_TEXT)
    match&.captures&.compact&.first
  end

  def known(provider, code, entry)
    Support::Finding.new(code: "message.#{provider}.#{code}", status: 'fail', title: entry['title'], detail: entry['detail'],
                         action: entry['action'], where: entry['where'])
  end

  def unknown(provider, code, error)
    Support::Finding.new(code: "message.#{provider}.#{code || 'unknown'}", status: 'fail',
                         title: 'El proveedor rechazó el mensaje', detail: error.to_s.squish.truncate(DETAIL_MAX).presence)
  end
end
