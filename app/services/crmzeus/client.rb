# CrmZeus E1 — cliente HTTP de la API externa de Kontrolya CRM Administrativo (CRMZeus), siempre desde el servidor:
# el token no viaja al navegador y no hay bloqueo de contenido mixto (Wintook en https, CRMZeus en http).
#
#   Crmzeus::Client.new(base_url: 'http://host:3000', token: '…').test_connection  # => 'Conexión establecida: …'
#   Crmzeus::Client.for_account(account)                                           # con el hook crmzeus activo
#
# Cualquier falla (red, token, respuesta) se levanta como Crmzeus::Client::Error con un mensaje para mostrar.
class Crmzeus::Client
  class Error < StandardError
    # El mensaje para el usuario: el de CRMZeus dentro del texto de `key` (p. ej. organizations.errors.crmzeus).
    def user_message(key)
      I18n.t(key, message: message)
    end
  end

  # 2026-12-19 — alta por v2 de algo que ya existe en CRMZeus (RFC no genérico, nombre comercial, razón social o clave):
  # 409 { error: true, code: 'exists', TIPO_ORG, CLIENTE_ID, message }. Crmzeus::CustomerSync lo liga y lo reenvía.
  class Exists < Error
    attr_reader :crmzeus_id, :tipo_org

    def initialize(message, crmzeus_id:, tipo_org:)
      super(message)
      @crmzeus_id = crmzeus_id.to_i
      @tipo_org = tipo_org.to_i
    end

    def prospect? = tipo_org == 2
  end

  API_PREFIX = '/apiCrm/externalAccess/accessToken/api'.freeze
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
    data = post('/v1/test')
    raise Error, data['TITULO'].presence || 'Conexión NO establecida: verificar credenciales' unless data.is_a?(Hash) && data['ERROR'].to_s == '0'

    data['TITULO'].presence || 'Conexión establecida'
  end

  # v2 (contrato claudeDev/api_wintook_organizaciones.md): sin CLIENTE_ID es alta, con él actualización (lo que no se manda
  # no se toca; sin CLAVE_CLIENTE_ID/DIR_CLI_ID usa los principales). Regresa { CLIENTE_ID, CLAVE (la final),
  # CLAVE_CLIENTE_ID, DIR_CLI_ID }. Las validaciones son de CRMZeus: 422 { error, message } llega en Error.
  def upsert_organization(body)
    data = post('/v2/org/upd_Organizacion', body)
    raise Error, 'CRMZeus no regresó el cliente' unless data.is_a?(Hash) && data['CLIENTE_ID'].present?

    data
  end

  # Catálogo de CRMZeus: getLst_TipoCliente, getLst_Giro, getLst_Ciudad… → renglones con su *_ID y NOMBRE.
  def catalog(name, filters = {})
    data = post("/v1/catalog/#{name}", filters)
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

    raise_exists(data, response)
    raise Error, error_message(data, response)
  end

  def raise_exists(data, response)
    return unless response.code.to_s == '409' && data.is_a?(Hash) && data['code'] == 'exists' && data['CLIENTE_ID'].to_i.positive?

    raise Exists.new(error_message(data, response), crmzeus_id: data['CLIENTE_ID'], tipo_org: data['TIPO_ORG'])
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
