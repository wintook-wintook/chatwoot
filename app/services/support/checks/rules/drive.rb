# Soporte eficiente · F8, Google Drive de la empresa: «no puedo subir archivos al expediente», «no aparece el archivo». Con la conexión
# pregunta a Google si todavía deja entrar y si la carpeta Kontrolya sigue ahí (solo lee; puede renovar el permiso, como al subir):
#   …call(file_name: 'contrato.pdf') · …call(customer: 'Acme')
class Support::Checks::Rules::Drive < Support::Checks::Rules::Base
  MODULE_KEY = 'drive'.freeze
  SETTINGS = 'Ajustes › Tu empresa › Almacenamiento y archivos'.freeze
  EXAMPLES = 3

  def call(file_name: nil, customer: nil)
    raise ArgumentError, 'Tu rol no entra a los archivos de clientes.' unless @grant.allowed?(:clients) || @grant.case_area_allowed?

    report('Google Drive y archivos', [connection_findings, (file_findings(file_name) if file_name.present?),
                                       (customer_finding(customer) if customer.present?)])
  end

  # También las usa el portal del cliente («Mis documentos» sube al mismo Drive).
  def connection_findings
    connection = @account.drive_connection
    return [off_finding] unless connection

    client = GoogleDrive::Client.new(connection)
    client.access_token
    [finding('connected', 'ok', "Google Drive está conectado con #{connection.google_email}"), root_finding(client, connection)]
  rescue GoogleDrive::Client::Error => e
    return [not_yours(e.kind)] if %i[google ours].include?(GoogleErrorReason.owner(e.kind))

    [finding('expired', 'fail', 'Google ya no deja entrar al Drive de la empresa',
             detail: 'Pasa cuando cambian la contraseña o quitan el permiso. No se puede subir ni descargar nada hasta reconectar.',
             action: 'Que un Administrador lo desconecte y lo conecte otra vez; los archivos no se pierden.', where: SETTINGS)]
  rescue SocketError, Timeout::Error, SystemCallError, OpenSSL::SSL::SSLError
    [finding('no_answer', 'unknown', 'Google no contestó al revisar el Drive', action: 'Vuelve a intentar en unos minutos.')]
  end

  private

  # GO1: ni la conexión ni los permisos de la empresa: Google caído o en su límite, o el servicio de Google del sistema.
  def not_yours(kind)
    status = GoogleErrorReason.owner(kind) == :ours ? 'fail' : 'warn'
    finding("google_#{kind}", status, "El Drive no contesta bien: #{GoogleErrorReason.text(kind)}", action: GoogleErrorReason.action(kind))
  end

  def off_finding
    finding('off', 'fail', 'La empresa no tiene conectado Google Drive: no se pueden subir archivos',
            detail: 'Los archivos del expediente y «Mis documentos» del portal se guardan ahí. Mientras, sí se pueden agregar ligas.',
            action: 'Que un Administrador le dé «Conectar Google Drive».', where: SETTINGS)
  end

  # Kontrolya recuerda su carpeta: si la borraron en Drive, lo nuevo no tiene dónde guardarse.
  def root_finding(client, connection)
    id = connection.folders['root']
    return if id.blank? || client.folder_alive?(id)

    finding('folder_gone', 'fail', 'La carpeta «Kontrolya» se borró en Google Drive: lo que suban falla o se va a la papelera',
            action: 'Restáurala desde la papelera de Drive. Si ya no está, que un Administrador desconecte el Drive y lo conecte otra vez.',
            where: SETTINGS)
  end

  def files = ClientFiles::Scope.new(@account, @grant)

  def file_findings(name)
    found = files.visible.where('client_files.name ILIKE ?', like(name)).includes(:contact, :organization, :case_ticket)
                 .recent_first.limit(EXAMPLES).to_a
    return found.map { |file| found_finding(file) } if found.any?

    removed = files.removed.exists?(['client_files.name ILIKE ?', like(name)])
    if removed
      return finding('file_removed', 'fail', "«#{name}» se quitó del expediente",
                     action: 'Si venía de una conversación, guárdalo otra vez desde el mensaje.')
    end

    finding('file_missing', 'warn', "No hay ningún archivo «#{name}» entre los que ves",
            detail: 'Kontrolya no enseña todo tu Drive: solo lo que se subió desde aquí o se eligió con «Buscar en Drive». ' \
                    'Un archivo que pusieron directo en la carpeta de Drive no aparece.',
            action: 'Agrégalo desde la pestaña «Archivos» del cliente, con «Buscar en Drive» o con su liga.')
  end

  def found_finding(file)
    owner = (file.organization || file.contact)&.name
    folio = file.case_ticket&.folio
    seen = file.visible_to_client || file.direction == 'client'
    finding('file_found', 'ok', "«#{file.name}» sí está, en el expediente de «#{owner}»#{" (caso #{folio})" if folio}",
            detail: "Se guardó el #{at(file.occurred_at)}. El cliente #{unless seen
                                                                          'no '
                                                                        end}lo ve en su portal.", where: "Clientes › «#{owner}» › Archivos")
  end

  def customer_finding(name)
    owner = visible_organizations.where('name ILIKE ?',
                                        like(name)).order(:id).first || visible_contacts.where('name ILIKE ?', like(name)).order(:id).first
    return finding('customer_missing', 'unknown', "No encontré al cliente «#{name}» entre los que ves") unless owner

    count = (owner.is_a?(Organization) ? files.for_organization(owner) : files.for_contact(owner)).count
    finding('customer_files', 'ok', "«#{owner.name}» tiene #{count} archivos a tu vista", where: "Clientes › «#{owner.name}» › Archivos")
  end
end
