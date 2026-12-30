# frozen_string_literal: true

# El Drive de la empresa (DriveConnection) por la API v3 de Google, con el permiso drive.file.
#   client = GoogleDrive::Client.new(connection)
#   client.upload(io, name:, mime_type:, folder_id:)  → { 'id', 'name', 'mimeType', 'size', 'webViewLink' }
#   client.folder_for(case_ticket: t) / (organization: o) / (contact: c) → id de Kontrolya / <cliente> / <caso>
#   client.file(id)                                    → metadatos (para «Elegir de Drive»)
#   client.create(name:, kind:, folder_id:)            → un Google Doc, Sheet o Slides nuevo y vacío (kind: document,
#                                                        spreadsheet, presentation)
#   client.download(id, mime_type)                     → [bytes, content_type, nombre]; Docs/Sheets/Slides como PDF
class GoogleDrive::Client
  API = 'https://www.googleapis.com/drive/v3'
  UPLOAD = 'https://www.googleapis.com/upload/drive/v3/files'
  TOKEN_URL = 'https://oauth2.googleapis.com/token'
  FOLDER = 'application/vnd.google-apps.folder'
  FIELDS = 'id,name,mimeType,size,webViewLink,iconLink'
  ROOT_NAME = 'Kontrolya'
  # Lo nativo de Google no se descarga tal cual: se exporta.
  EXPORTS = {
    'application/vnd.google-apps.document' => 'application/pdf',
    'application/vnd.google-apps.spreadsheet' => 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    'application/vnd.google-apps.presentation' => 'application/pdf'
  }.freeze

  # Lo que se puede crear desde el expediente («Nuevo»).
  NATIVE = {
    'document' => 'application/vnd.google-apps.document',
    'spreadsheet' => 'application/vnd.google-apps.spreadsheet',
    'presentation' => 'application/vnd.google-apps.presentation'
  }.freeze

  # kind: qué le pasó a Google (GoogleErrorReason); el mensaje es el de la pantalla.
  class Error < StandardError
    attr_reader :kind

    def initialize(message = nil, kind: nil)
      super(message)
      @kind = kind
    end
  end

  def initialize(connection)
    @connection = connection
  end

  def upload(io, name:, mime_type:, folder_id:)
    io.rewind if io.respond_to?(:rewind)
    boundary = "kontrolya#{SecureRandom.hex(8)}"
    meta = { name: name, parents: [folder_id] }.to_json
    body = "--#{boundary}\r\nContent-Type: application/json; charset=UTF-8\r\n\r\n#{meta}\r\n" \
           "--#{boundary}\r\nContent-Type: #{mime_type}\r\n\r\n".b + io.read.b + "\r\n--#{boundary}--".b
    parse(HTTParty.post("#{UPLOAD}?uploadType=multipart&supportsAllDrives=true&fields=#{FIELDS}",
                        headers: auth.merge('Content-Type' => "multipart/related; boundary=#{boundary}"), body: body))
  end

  def create(name:, kind:, folder_id:)
    mime = NATIVE.fetch(kind.to_s) { raise Error, I18n.t('client_files.errors.bad_kind') }
    body = { name: name, mimeType: mime, parents: [folder_id] }.to_json
    parse(HTTParty.post("#{API}/files?supportsAllDrives=true&fields=#{FIELDS}", headers: auth.merge('Content-Type' => 'application/json'),
                                                                                body: body))
  end

  def file(id) = parse(HTTParty.get("#{API}/files/#{CGI.escape(id)}?supportsAllDrives=true&fields=#{FIELDS}", headers: auth))

  # ¿La carpeta sigue ahí? Borrada para siempre da 404; en la papelera, trashed.
  def folder_alive?(id)
    response = HTTParty.get("#{API}/files/#{CGI.escape(id)}?supportsAllDrives=true&fields=id,trashed", headers: auth)
    return false if response.code == 404

    parse(response)['trashed'] != true
  end

  def download(id, mime_type)
    export = EXPORTS[mime_type]
    path = "#{API}/files/#{CGI.escape(id)}"
    url = export ? "#{path}/export?mimeType=#{CGI.escape(export)}" : "#{path}?alt=media&supportsAllDrives=true"
    response = HTTParty.get(url, headers: auth)
    raise Error, "Drive #{response.code}" unless response.success?

    [response.body, export || mime_type, export]
  end

  # Para el selector de Google («Elegir de Drive») en el navegador.
  def access_token
    refresh! if @connection.token_expired?
    @connection.access_token
  end

  # Kontrolya / <organización o contacto> / <folio – título>: las crea la primera vez y las recuerda.
  def folder_for(case_ticket: nil, organization: nil, contact: nil)
    owner = client_folder(organization || case_ticket&.organization, contact || case_ticket&.contact)
    return owner unless case_ticket

    ensure_folder("case:#{case_ticket.id}", [case_ticket.folio, case_ticket.title].compact_blank.join(' – ').first(120), owner)
  end

  private

  def root = ensure_folder('root', ROOT_NAME, nil)

  def client_folder(organization, contact)
    return ensure_folder("org:#{organization.id}", organization.name, root) if organization
    return ensure_folder("contact:#{contact.id}", contact.name.presence || "Contacto #{contact.id}", root) if contact

    root
  end

  def ensure_folder(key, name, parent)
    @connection.folders[key] || begin
      meta = { name: name.to_s.tr('/', '-').first(200), mimeType: FOLDER }
      meta[:parents] = [parent] if parent
      id = parse(HTTParty.post("#{API}/files?supportsAllDrives=true&fields=id", headers: auth.merge('Content-Type' => 'application/json'),
                                                                                body: meta.to_json))['id']
      @connection.remember_folder(key, id)
      id
    end
  end

  def auth
    refresh! if @connection.token_expired?
    { 'Authorization' => "Bearer #{@connection.access_token}" }
  end

  def refresh!
    response = HTTParty.post(TOKEN_URL, body: { client_id: GlobalConfigService.load('GOOGLE_OAUTH_CLIENT_ID', nil),
                                                client_secret: GlobalConfigService.load('GOOGLE_OAUTH_CLIENT_SECRET', nil),
                                                refresh_token: @connection.refresh_token, grant_type: 'refresh_token' })
    unless response.success?
      raise Error.new(I18n.t('client_files.errors.drive_expired'), kind: GoogleErrorReason.kind("error #{response.code}: #{response.body}"))
    end

    @connection.update_tokens(access_token: response.parsed_response['access_token'],
                              expires_at: Time.current + response.parsed_response['expires_in'].to_i.seconds)
  end

  def parse(response)
    return response.parsed_response if response.success?

    raise Error.new(I18n.t('client_files.errors.drive_failed', code: response.code),
                    kind: GoogleErrorReason.kind("error #{response.code}: #{response.body}"))
  end
end
