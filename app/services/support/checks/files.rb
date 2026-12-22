# Agente de soporte · F14 (docs/agente_soporte_plan.md §10.1): «no puedo subir el archivo».
#   Support::Checks::Files.new(account:, user:, grant:, zone:).call                               → espacio y topes
#   …call(file_name: 'cotizacion.zip', size_mb: 12, where: 'chat', channel: 'whatsapp')       → si ESE archivo entra
# El espacio de la cuenta (Accounts::StorageUsage: al 100 % se bloquea lo que el equipo sube a mano) y las reglas de
# archivos (UploadRules: tipos permitidos y tope por lugar, por cuenta y por canal). Las mismas palabras que la pantalla.
class Support::Checks::Files
  PLACES = { 'chat' => :chat, 'document' => :document, 'field' => :field }.freeze
  PLACE_NAMES = { chat: 'conversaciones', document: 'expediente y portal', field: 'evidencias de campo' }.freeze
  CHANNELS = %w[whatsapp email sms].freeze

  def initialize(account:, user:, grant:, zone: Time.zone)
    @account = account
    @user = user
    @grant = grant
    @zone = zone
  end

  def call(file_name: nil, size_mb: nil, where: nil, channel: nil)
    place = PLACES.fetch(where.to_s, :chat)
    findings = [storage_finding, limits_finding(place)]
    # Los motivos de UploadRules en español, como el resto de las revisiones.
    findings << I18n.with_locale(:es) { file_finding(file_name, size_mb, place, channel) } if file_name.present? || size_mb.present?
    Support::Report.new(check: 'files', target: 'Archivos y espacio', findings: findings)
  end

  private

  def storage_finding
    usage = Accounts::StorageUsage.new(@account)
    used = Accounts::StorageUsage.human(usage.used)
    limit = Accounts::StorageUsage.human(usage.limit)
    case usage.level
    when 'full'
      finding('files.storage.full', 'fail', "Tu espacio está lleno (#{used} de #{limit})",
              detail: 'Mientras esté lleno no se puede subir nada a mano (conversaciones y evidencias). Lo que mandan tus ' \
                      'clientes sí sigue llegando.',
              action: 'Pide más espacio a Kontrolya (levanta un caso a soporte) o borra archivos que ya no necesites.')
    when 'warn'
      finding('files.storage.warn', 'warn', "Tu espacio va en #{usage.percent.round} % (#{used} de #{limit})",
              detail: 'Al llegar al 100 % ya no se podrá subir nada a mano.')
    else
      finding('files.storage.ok', 'ok', "Tu espacio va en #{usage.percent.round} % (#{used} de #{limit})")
    end
  end

  def limits_finding(place)
    finding('files.limits', 'ok', "En #{PLACE_NAMES[place]} se pueden subir archivos de hasta #{UploadRules.max_mb(place, @account)} MB",
            detail: "Tipos permitidos: #{UploadRules.extensions(place).join(', ')}.")
  end

  def file_finding(name, size_mb, place, channel)
    name = name.presence || 'archivo.pdf'
    error = UploadRules.error_for(name: name, content_type: nil, size: (size_mb.to_f * 1.megabyte).to_i, context: place,
                                  account: @account, channel: (channel if CHANNELS.include?(channel.to_s)))
    error ||= Accounts::StorageUsage.block_reason(@account, (size_mb.to_f * 1.megabyte).to_i) if place != :document
    return finding('files.file.ok', 'ok', "«#{name}» sí entra", detail: 'Si aun así no sube, dime qué mensaje te salió.') unless error

    finding('files.file.blocked', 'fail', "«#{name}» no entra: #{error}",
            action: 'Comprímelo o guárdalo en otro formato permitido; si es más grande, compártelo con una liga (Drive).')
  end

  def finding(code, status, title, **opts) = Support::Finding.new(code: code, status: status, title: title, **opts.slice(:detail, :action, :where))
end
