# Soporte · A0 (docs/dali_terceros_y_correo_plan.md §7): el agente se quedó sin el dato, ¿la fuente que consultó servía a esa hora?
# Con lo que ya guarda el sistema: el último resultado del ERP y de la hoja en vivo (Support::ResourceStatus) y la sincronización de
# Docs y Hojas. No le pregunta nada a nadie.
#   fail  no pudo leerla: el ERP falló en ese mensaje, o la fuente nunca se ha leído
#   warn  leyó una copia anterior: el dato puede estar ya en el archivo (entonces «no encontró» tampoco queda comprobado: Reading)
# Si la falla empezó después del mensaje, no tuvo que ver.
class Support::TurnReview::SourceState
  FILES = Support::Checks::Knowledge::FILE_SOURCES
  NAMED = /\{\{\s*(?:hoja_buscar|hoja|doc)\s*:\s*([^}|]+)/i

  def initialize(turn)
    @turn = turn
  end

  def call = @call ||= @turn.without_data? ? [*erp, *files].compact.uniq(&:code) : []

  private

  def build(...) = Support::TurnReview.finding(...)

  # ---- ERP (solo el 1.0 lo consulta) ----
  def erp
    return [] unless @turn.engine == '1'

    contact, inbox = @turn.conversation.values_at(:contact, :inbox)
    renderer = ExternalDb::ConsultaDirectiveRenderer.new(account: @turn.account, contact: contact, inbox: inbox)
    directives = ExternalDb::ConsultaDirectiveRenderer.parse(@turn.route&.directive)
    directives.filter_map { |directive| renderer.connection_for(directive) }.uniq.filter_map { |connection| erp_down(connection) }
  end

  def erp_down(connection)
    return unless failing?(Support::ResourceStatus.read('erp', connection.id))

    build('provider.erp_unavailable', 'fail', "«#{connection.name}» no contestó cuando el agente lo consultó",
          detail: 'Por eso contestó sin el dato: no quiere decir que falte.',
          action: 'Revisa que el sistema administrativo esté prendido y que su conexión tenga los datos correctos.',
          where: format(Support::Checks::Knowledge::ERP_WHERE, name: connection.name))
  end

  # ---- Docs y Hojas ----
  def files = sources.map { |source| unread(source) || live_copy(source) }

  def sources
    scope = @turn.account.knowledge_sources.where(status: 'active', source_type: FILES)
    names = used_names.map { |name| name.to_s.split('|').first.to_s.strip.downcase }.compact_blank.uniq
    names.empty? ? [] : scope.where('LOWER(name) IN (?)', names).to_a
  end

  def used_names
    return Array(@turn.trace['sources']).pluck('name') if @turn.engine == '2'

    [@turn.trace.dig('fuente', 'nombre'), *@turn.route&.directive.to_s.scan(NAMED).flatten].compact
  end

  # Desde antes del mensaje no se puede leer (sync_status guarda el último intento).
  def unread(source)
    return unless source.sync_status == 'error' && source.updated_at <= @turn.ends_at
    return copy(source) if source.last_synced_at

    build('setup.source_unread', 'fail', "El sistema no ha podido leer «#{source.name}»",
          detail: 'El agente buscó ahí y no había nada que leer: no quiere decir que falte el dato.',
          action: 'Revisa por qué no se sincroniza esa fuente y dale «Sincronizar ahora».', where: where(source))
  end

  def live_copy(source) = (copy(source) if failing?(Support::ResourceStatus.read('sheet_live', source.id)))

  def copy(source)
    build('setup.source_stale', 'warn', "El agente buscó en una copia anterior de «#{source.name}»: el sistema no pudo leer la más reciente",
          detail: 'Si el dato ya está en el archivo, el agente todavía no lo ve.',
          action: 'Revisa por qué no se puede leer esa fuente antes de agregarle información.', where: where(source))
  end

  def where(source) = format(Support::Checks::Knowledge::KB_WHERE, name: source.name)

  # ¿Falló en ese mensaje? El último error fue entonces, o venía fallando desde antes y todavía no se arreglaba.
  def failing?(status)
    error, first, good = status.to_h.values_at('last_error_at', 'first_error_at', 'last_ok_at').map { |at| at && Time.zone.parse(at) }
    return false if error.nil? || error < @turn.starts_at.floor

    error <= @turn.ends_at || still_down?(first, good)
  end

  def still_down?(first, good) = first.present? && first <= @turn.ends_at && (good.nil? || good < @turn.starts_at)
end
