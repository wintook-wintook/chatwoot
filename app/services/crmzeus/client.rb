# CrmZeus E1 — cliente HTTP de la API externa de Kontrolya CRM Administrativo (CRMZeus), siempre desde el servidor:
# el token no viaja al navegador y no hay bloqueo de contenido mixto (Wintook en https, CRMZeus en http).
#
#   Crmzeus::Client.new(base_url: 'http://host:3000', token: '…').test_connection  # => 'Conexión establecida: …'
#   Crmzeus::Client.for_account(account)                                           # con el hook crmzeus activo
#
# Cualquier falla (red, token, respuesta) se levanta como Crmzeus::Client::Error con un mensaje para mostrar.
class Crmzeus::Client
  class Error < StandardError; end

  API_PREFIX = '/apiCrm/externalAccess/accessToken/api/v1'.freeze
  OPEN_TIMEOUT = 5
  READ_TIMEOUT = 30

  def self.for_account(account)
    hook = account.hooks.find_by(app_id: 'crmzeus', status: 'enabled')
    raise Error, 'La integración con Kontrolya CRM Administrativo no está activa' unless hook

    new(base_url: hook.settings['api_url_base'], token: hook.settings['api_access_token'])
  end

  def initialize(base_url:, token:)
    raise Error, 'URL y token de CRMZeus son requeridos' if base_url.blank? || token.blank?

    @base_url = base_url.to_s.strip.chomp('/')
    @token = token.to_s.strip
  end

  # CRMZeus contesta 200 con ERROR '0' (todo bien) o '1' (conecta pero las bases no tienen la versión mínima).
  def test_connection
    data = post('/test')
    raise Error, data['TITULO'].presence || 'Conexión NO establecida: verificar credenciales' unless data.is_a?(Hash) && data['ERROR'].to_s == '0'

    data['TITULO'].presence || 'Conexión establecida'
  end

  # Alta (sin CLIENTE_ID) o actualización (con CLIENTE_ID, CLAVE_CLIENTE_ID y DIR_CLI_ID) del cliente: regresa el body con CLIENTE_ID.
  # Las validaciones (clave, mascarilla, duplicados…) son de CRMZeus; su mensaje llega en Error.
  def upsert_organization(body)
    data = post('/org/upd_Organizacion', body)
    raise Error, 'CRMZeus no regresó el cliente' unless data.is_a?(Hash) && data['CLIENTE_ID'].present?

    data
  end

  # El cliente con sus ids de clave (CLAVE_CLIENTE_ID) y domicilio principal (DIR_CLI_ID); nil si no existe.
  def organization(cliente_id)
    data = post('/org/get_Organizacion', { CLIENTE_ID: cliente_id.to_i })
    data.is_a?(Array) ? data.first : data.presence
  end

  # Catálogo de CRMZeus: getLst_TipoCliente, getLst_Giro, getLst_Ciudad… → renglones con su *_ID y NOMBRE.
  def catalog(name, filters = {})
    data = post("/catalog/#{name}", filters)
    data.is_a?(Array) ? data : []
  end

  def post(path, body = {})
    uri = endpoint(path)
    request = Net::HTTP::Post.new(uri)
    request['Content-Type'] = 'application/json'
    request['api_access_token'] = @token
    request.body = body.to_json

    response = Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == 'https',
                                                   open_timeout: OPEN_TIMEOUT, read_timeout: READ_TIMEOUT) do |http|
      http.request(request)
    end
    parse(response)
  rescue Error
    raise
  rescue Net::OpenTimeout, Net::ReadTimeout
    raise Error, "CRMZeus no respondió a tiempo (#{@base_url})"
  rescue StandardError => e
    raise Error, "No se pudo conectar con CRMZeus (#{@base_url}): #{e.message}"
  end

  private

  def endpoint(path)
    uri = URI.parse("#{@base_url}#{API_PREFIX}#{path}")
    raise Error, 'La URL de CRMZeus debe empezar con http:// o https://' unless uri.is_a?(URI::HTTP) && uri.host.present?

    uri
  rescue URI::InvalidURIError
    raise Error, 'La URL de CRMZeus no es válida'
  end

  def parse(response)
    data = begin
      JSON.parse(response.body.to_s)
    rescue JSON::ParserError
      nil
    end
    return data if response.is_a?(Net::HTTPSuccess) && !data.nil?

    raise Error, error_message(data, response)
  end

  # Formatos de error de CRMZeus: [{ error: true, opc: '…' }] (token), '…' (upSert: 500 con el texto),
  # { error:, message: } (prompt de la API), { error: {…} } (excepción, sin texto útil) y la traza como texto (500).
  def error_message(data, response)
    item = data.is_a?(Array) ? data.first : data
    message = item.is_a?(Hash) ? item.values_at('message', 'opc', 'info').grep(String).find(&:present?) : item
    message = message.lines.first.to_s.strip if message.is_a?(String) # una traza (err.stack) solo con su primera línea
    message.presence.is_a?(String) ? message : "CRMZeus respondió #{response.code}"
  end
end
