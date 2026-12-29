# Soporte: configuración o código · G0: de qué empresa, conversación, mensaje y agente es lo que se está haciendo, para ligar
# un error aunque se atrape muy adentro.
#   Support::ErrorContext.with(account_id: 2, message_id: 9) { … }   se suma a lo que ya había y se quita al salir
# Si el bloque truena, el error se lleva el contexto: a Sidekiq y a la pantalla les llega cuando el bloque ya terminó.
module Support::ErrorContext
  KEY = :support_error_context
  KEYS = %i[account_id conversation_id message_id tracking_template_id].freeze

  module_function

  def current = Thread.current[KEY] || {}

  def with(**ids)
    before = Thread.current[KEY]
    Thread.current[KEY] = current.merge(ids.slice(*KEYS).compact)
    yield
  rescue StandardError => e
    attach(e)
    raise
  ensure
    Thread.current[KEY] = before
  end

  # El de más adentro sabe más: no se pisa.
  def attach(error)
    return if error.frozen? || error.instance_variable_defined?(:@support_context)

    error.instance_variable_set(:@support_context, current)
  end

  def of(error) = current.merge(error.instance_variable_get(:@support_context) || {})
end
