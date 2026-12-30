# Agente de soporte · F14 (docs/agente_soporte_plan.md §10.1): «mi agente no sabe lo que le enseñé», «no lee mi Doc /
# mi hoja», «no encuentra el producto / el saldo».
#   Support::Checks::Knowledge.new(account:, user:, grant:, zone:).call               → todo de un vistazo
#   …call(source: 'Lista de precios')                                              → solo esa fuente (o conexión ERP)
# Con permiso de «Agentes IA». Revisa:
#   respuestas predefinidas: sin vectorizar, sin OpenAI, con falla y por qué (CannedResponseFinder#summary, lo mismo
#     que la pantalla) · fuentes (Docs, Hojas, foro): con error al sincronizar y el motivo, nunca sincronizadas, vacías,
#     atoradas sincronizando, la hoja en vivo que no se pudo leer (Support::ResourceStatus 'sheet_live') ·
#   conexiones al ERP: su último error guardado al consultar (D15: no se conecta a la base del cliente para revisar).
class Support::Checks::Knowledge
  STUCK = 30.minutes
  FILE_SOURCES = %w[google_doc google_sheet].freeze
  KB_WHERE = 'Base de Conocimiento › «%<name>s»'.freeze
  CANNED_WHERE = 'Respuestas predefinidas'.freeze
  ERP_WHERE = 'Ajustes › Integraciones › Sistema administrativo (ERP) › «%<name>s»'.freeze
  # El error del ERP en palabras (el texto original va en el detalle).
  ERP_KINDS = [
    [/login|password|contraseñ|authentication|access denied|user name/i, 'El ERP rechazó el usuario o la contraseña',
     'Revisa el usuario y la contraseña de la conexión (¿los cambiaron en el ERP?).'],
    [/timed? ?out|timeout|refused|unreachable|could not connect|no route|network|ECONN|getaddrinfo/i,
     'No se pudo llegar al servidor del ERP', 'Revisa que el servidor esté prendido y que el puerto esté abierto hacia internet.'],
    [%r{database|I/O error|cannot open|no such file|not found}i, 'No encontró la base de datos del ERP',
     'Revisa el nombre o la ruta de la base de datos en la conexión (¿cambió de empresa o de año?).']
  ].freeze

  def initialize(account:, user:, grant:, zone: Time.zone)
    @account = account
    @user = user
    @grant = grant
    @zone = zone
  end

  def call(source: nil)
    raise ArgumentError, 'No tienes acceso a Agentes IA: pídeselo al Administrador.' unless @grant.allowed?('ai_agents')
    return one(source) if source.present?

    findings = canned_findings + sources.flat_map { |item| source_findings(item) } + connections.flat_map { |conn| erp_findings(conn) }
    findings = [synced] if findings.none?(&:problem?)
    Support::Report.new(check: 'knowledge', target: 'Lo que sabe tu agente', findings: findings)
  end

  private

  # GO2: para preguntarle a Google por el archivo, con la conexión de quien pregunta.
  def my_google = UserCalendarIntegration.find_by(account_id: @account.id, user_id: @user.id)

  def synced
    finding('knowledge.ok', 'ok', 'Tus fuentes están sincronizadas',
            detail: 'Solo dice que se leen bien; no que tu agente las tenga elegidas ni que traigan ese dato.')
  end

  def sources = @account.knowledge_sources.where(status: 'active').where.not(source_type: %w[canned_response article])
  def connections = ExternalDbConnection.where(account_id: @account.id, active: true)
  def at(time) = Time.zone.parse(time.to_s).in_time_zone(@zone).strftime('%d/%m a las %H:%M')

  def one(value)
    like = "%#{ActiveRecord::Base.sanitize_sql_like(value.to_s)}%"
    if (item = sources.where('name ILIKE ?', like).first)
      findings = source_findings(item) + Support::Checks::GoogleFile.new(item, integration: my_google, zone: @zone).findings
      if findings.none?(&:problem?)
        findings = [finding('knowledge.source.ok', 'ok', "«#{item.name}» está al día", detail: synced_text(item)),
                    *findings]
      end
      return Support::Report.new(check: 'knowledge', target: "Fuente «#{item.name}»", findings: findings)
    end
    conn = connections.where('name ILIKE ?', like).first || raise(ArgumentError, 'No encontré esa fuente ni esa conexión.')
    Support::Report.new(check: 'knowledge', target: "Conexión «#{conn.name}»", findings: erp_findings(conn, deep: true))
  end

  # ---- respuestas predefinidas ----
  def canned_findings
    summary = CannedResponseFinder.new(@account, {}).summary
    [
      summary[:no_key].positive? && finding('knowledge.canned.no_key', 'fail',
                                            "#{summary[:no_key]} respuestas predefinidas no las usa tu agente: falta activar OpenAI",
                                            action: 'Activa la integración de OpenAI (Ajustes › Integraciones).'),
      summary[:missing].positive? && finding('knowledge.canned.missing', 'warn', "#{summary[:missing]} respuestas predefinidas sin vectorizar",
                                             detail: 'Tu agente todavía no las encuentra.', action: 'Usa «Vectorizar» en la lista.',
                                             where: CANNED_WHERE),
      summary[:failed].positive? && canned_failed(summary[:failed])
    ].select(&:itself)
  end

  def canned_failed(count)
    reasons = @account.canned_responses.where(embedding_status: 'failed').where.not(embedding_error: [nil, ''])
                      .group(:embedding_error).order(Arel.sql('COUNT(*) DESC')).limit(2).count.keys
    finding('knowledge.canned.failed', 'fail', "#{count} respuestas predefinidas no se pudieron vectorizar",
            detail: reasons.join(' · ').presence, action: 'Usa «Reintentar» en la lista; si vuelve a fallar, revisa tu saldo de OpenAI.',
            where: CANNED_WHERE, fix: { key: 'canned_retry' })
  end

  # A3 (F20): solo Docs y Hojas se vuelven a sincronizar con el botón.
  def resync(item) = (FILE_SOURCES.include?(item.source_type) ? { key: 'knowledge_resync', params: { source_id: item.id } } : nil)

  # ---- fuentes (Docs, Hojas, foro) ----
  def source_findings(item)
    where = format(KB_WHERE, name: item.name)
    return [sync_error(item, where)] if item.sync_status == 'error'

    if stuck?(item)
      return [finding('knowledge.source.stuck', 'warn', "«#{item.name}» lleva mucho sincronizando", where: where, fix: resync(item),
                                                                                                    action: 'Dale «Sincronizar ahora» otra vez.')]
    end

    [never_synced(item, where), empty(item, where), live_error(item, where)].compact
  end

  def sync_error(item, where)
    finding('knowledge.source.sync_error', 'fail', "«#{item.name}» no se pudo sincronizar", detail: item.config.to_h['last_error'],
                                                                                            where: where, action: file_action(item),
                                                                                            fix: resync(item))
  end

  def file_action(item)
    known = GoogleErrorReason.action(item.config.to_h['last_error_kind'])
    return known if known
    return 'Vuelve a darle «Sincronizar ahora».' unless FILE_SOURCES.include?(item.source_type)

    'Revisa que el archivo siga compartido con la cuenta de Google conectada y que la liga sea la correcta; luego «Sincronizar ahora».'
  end

  def stuck?(item) = item.sync_status == 'syncing' && item.updated_at < STUCK.ago

  def never_synced(item, where)
    return unless FILE_SOURCES.include?(item.source_type) && item.last_synced_at.nil?

    finding('knowledge.source.never_synced', 'warn', "«#{item.name}» nunca se ha sincronizado", where: where, fix: resync(item),
                                                                                                action: 'Dale «Sincronizar ahora».')
  end

  def empty(item, where)
    return unless item.last_synced_at && FILE_SOURCES.include?(item.source_type) && !content?(item)

    finding('knowledge.source.empty', 'warn', "«#{item.name}» se sincronizó pero quedó vacía",
            where: where, action: 'Revisa que el archivo tenga texto (o renglones) y la pestaña correcta.')
  end

  def content?(item)
    return item.google_sheet_rows.exists? if item.source_type == 'google_sheet' && item.respond_to?(:google_sheet_rows)

    item.knowledge_items.exists?
  end

  def live_error(item, where)
    status = Support::ResourceStatus.read('sheet_live', item.id)
    return unless status && status['last_error_at'].to_s > status['last_ok_at'].to_s

    finding('knowledge.source.live_error', 'warn', "La hoja en vivo «#{item.name}» no se pudo leer desde el #{at(status['first_error_at'])}",
            detail: "Tu agente usa la última foto (#{synced_text(item)}). Error: #{status['error']}", where: where,
            action: GoogleErrorReason.action(GoogleErrorReason.kind(status['error'])) ||
                    'Revisa que la hoja siga compartida con la cuenta de Google conectada.')
  end

  def synced_text(item) = item.last_synced_at ? "sincronizada el #{at(item.last_synced_at)}" : 'sin sincronizar'

  # ---- ERP ----
  # En el vistazo solo si está fallando; a fondo, también si respondió o no hay registro.
  def erp_findings(conn, deep: false)
    status = Support::ResourceStatus.read('erp', conn.id)
    return deep ? [erp_unknown(conn)] : [] if status.nil?
    return [erp_error(conn, status)] if status['last_error_at'].to_s > status['last_ok_at'].to_s

    deep ? [finding('knowledge.erp.ok', 'ok', "La conexión «#{conn.name}» respondió el #{at(status['last_ok_at'])}")] : []
  end

  def erp_error(conn, status)
    title, action = erp_kind(status['error'])
    detail = "Desde el #{at(status['first_error_at'])} (#{status['context'] || 'consulta'}): #{status['error']}"
    finding('knowledge.erp.error', 'fail', "«#{conn.name}»: #{title}", where: format(ERP_WHERE, name: conn.name), action: action,
                                                                       detail: detail)
  end

  def erp_unknown(conn)
    finding('knowledge.erp.unknown', 'unknown', "No hay consultas registradas de «#{conn.name}»",
            detail: 'Se registran desde que se instaló esta revisión; no se prueba la conexión para no tocar la base del cliente.')
  end

  def erp_kind(error)
    found = ERP_KINDS.find { |pattern, _title, _action| error.to_s.match?(pattern) }
    found ? found.drop(1) : ['La consulta al ERP dio error', 'Revisa la consulta en la Consola del ERP; si sigue, levanta un caso a soporte.']
  end

  def finding(code, status, title,
              **opts)
    Support::Finding.new(code: code, status: status, title: title, **opts.slice(:detail, :action, :where, :fix))
  end
end
