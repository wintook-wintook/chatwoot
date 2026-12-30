# GO0 (docs/dali_terceros_y_correo_plan.md §6): qué le pasó a Google, en palabras, y de quién es. Lo usan la sincronización de Docs y
# Hojas, la pantalla del calendario y Dali.
#   GoogleErrorReason.kind('Sheets API error 429: …') → :limit
#   GoogleErrorReason.text(:limit) / .action(:limit)
# :reconnect y :scopes son de la persona; :no_access, :wrong_type y :range, del archivo; :limit y :down, de Google; :ours, de nosotros.
module GoogleErrorReason
  KINDS = [
    [:ours, /accessNotConfigured|has not been used in project|it is disabled|SERVICE_DISABLED|invalid_client|unauthorized_client/i],
    [:reconnect, /invalid_grant|refresh_token|UNAUTHENTICATED|Invalid Credentials|error 401/i],
    [:scopes, /SCOPE_INSUFFICIENT|insufficientPermissions|insufficient authentication/i],
    [:limit, /rateLimitExceeded|RATE_LIMIT|RESOURCE_EXHAUSTED|quota|error 429/i],
    [:wrong_type, /Export only supports|fileNotExportable|not supported for this document/i],
    [:range, /Unable to parse range/i],
    [:no_access, /error 40[34]|not ?found|forbidden|PERMISSION_DENIED/i],
    [:down, /error 5\d\d|timed? ?out|execution expired|ECONN|getaddrinfo|SSL_|Token refresh failed/i]
  ].freeze

  TEXTS = {
    ours: ['El servicio de Google del sistema no está bien configurado: no es algo que tú hayas hecho.', 'Levanta un caso a soporte.'],
    reconnect: ['La conexión con Google venció o se quitó.', 'Vuelve a conectar la cuenta de Google (Agenda › Calendario › «Reconectar»).'],
    scopes: ['A la conexión de Google le faltan permisos.', 'Vuelve a conectar la cuenta de Google y acepta todos los permisos.'],
    limit: ['Google puso un límite temporal de consultas.', 'Espera unos minutos y vuelve a intentarlo.'],
    down: ['Google no respondió.', 'Suele ser pasajero: vuelve a intentarlo en unos minutos.'],
    wrong_type: ['El archivo no es de este tipo (por ejemplo, es un Excel subido a Drive).',
                 'Ábrelo en Google y guárdalo como Doc u Hoja de Google.'],
    range: ['La pestaña o el rango elegido no existe en la hoja.', 'Revisa el nombre de la pestaña y el rango de esa fuente.'],
    no_access: ['La cuenta de Google conectada no puede ver el archivo, o ya no existe.',
                'Revisa que la liga sea la correcta y que el archivo esté compartido con la cuenta de Google conectada.'],
    not_connected: ['No hay ninguna cuenta de Google conectada.', 'Conecta tu cuenta de Google (Agenda › Calendario) y sincroniza de nuevo.'],
    no_file: ['La fuente no tiene la liga del archivo.', 'Edita la fuente y pega la liga completa.'],
    empty: ['El documento no tiene texto.', 'Escribe su contenido y sincroniza de nuevo.'],
    openai: ['El archivo sí se leyó, pero OpenAI no lo procesó: tu agente todavía no puede buscar en él.',
             'Revisa la llave y el saldo de OpenAI (Ajustes › Integraciones) y sincroniza de nuevo.']
  }.freeze

  # De quién es: :yours (tu conexión o tu archivo), :google o :ours. Lo nuestro se levanta como caso.
  OWNERS = { limit: :google, down: :google, ours: :ours }.freeze

  module_function

  def owner(kind) = kind && OWNERS.fetch(kind.to_sym, :yours)
  def kind(error) = KINDS.find { |_kind, pattern| error.to_s.match?(pattern) }&.first
  def text(kind) = TEXTS[kind&.to_sym]&.first
  def action(kind) = TEXTS[kind&.to_sym]&.last
end
