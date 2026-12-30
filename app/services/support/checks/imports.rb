# Agente de soporte · F16 (docs/agente_soporte_plan.md §10.1, D14): «subí mi Excel y no entraron todos».
#   Support::Checks::Imports.new(account:, user:, grant:, zone:).call                 → lo importado en 30 días
#   …call(kind: 'contacts' | 'receivables' | 'demo')                                → solo esa importación
# Qué filas se rechazaron y por qué, agrupado por motivo, con lo que ya guarda cada importación (D14: solo las
# rechazadas, máx. 500 leídas): contactos (el CSV de rechazados con su columna «errors»), cobranza (stats.errors) y
# demo (todo o nada: el último error en Support::ResourceStatus). Solo Administradores: ellos importan.
class Support::Checks::Imports
  RECENT = 30.days
  STUCK = 30.minutes
  MAX_ROWS = 500
  KINDS = %w[contacts receivables demo].freeze
  WHERE = { 'contacts' => 'Contactos › Importar contactos', 'receivables' => 'Cobranza › Subir cartera',
            'demo' => 'Ajustes › Demostraciones › Importar una demo' }.freeze

  def initialize(account:, user:, grant:, zone: Time.zone)
    @account = account
    @user = user
    @grant = grant
    @zone = zone
  end

  def call(kind: nil)
    raise ArgumentError, 'Las importaciones solo las revisa un Administrador de la cuenta.' unless @grant.admin?

    kinds = KINDS.include?(kind.to_s) ? [kind.to_s] : KINDS
    findings = kinds.flat_map { |name| send("#{name}_findings") }
    findings = [finding('import.none', 'ok', 'No hay importaciones en los últimos 30 días')] if findings.empty?
    Support::Report.new(check: 'import', target: 'Importaciones', findings: findings)
  end

  private

  def at(time) = Time.zone.parse(time.to_s).in_time_zone(@zone).strftime('%d/%m a las %H:%M')

  # ---- contactos ----
  def contacts_findings
    @account.data_imports.where(created_at: RECENT.ago..).order(created_at: :desc).limit(3).filter_map { |item| contact_import(item) } +
      [empty_contacts].compact
  end

  # M1 (docs/dali_terceros_y_correo_plan.md §5): antes, con otros encabezados, entraban contactos sin ningún dato. Solo se dice cuántos hay (T-D12):
  # los creados mientras corría una importación, sin correo, teléfono, identificador ni conversaciones.
  def empty_contacts
    windows = @account.data_imports.where(data_type: 'contacts').where('data_imports.created_at <= contacts.created_at')
                      .where("data_imports.updated_at + interval '1 minute' >= contacts.created_at")
    count = @account.contacts.where("COALESCE(contacts.email, '') = '' AND COALESCE(contacts.phone_number, '') = ''")
                    .where("COALESCE(contacts.identifier, '') = ''").where.missing(:conversations).where(windows.arel.exists).distinct.count
    return if count.zero?

    title = count == 1 ? 'contacto importado quedó' : 'contactos importados quedaron'
    finding('import.contacts.empty', 'warn', "#{count} #{title} sin correo ni teléfono",
            detail: 'Al importarlos no se reconocieron las columnas del archivo.', where: 'Contactos',
            action: 'Sube otra vez ese archivo con los encabezados nombre, correo y teléfono. Los vacíos no se borran solos.')
  end

  def contact_import(item)
    head = "La importación de contactos del #{at(item.created_at)}"
    return contact_failed(item, head) if item.failed?
    return stuck(item, head) if item.pending? || item.processing?

    contacts_done(item, head)
  end

  def contacts_done(item, head)
    rejected = item.total_records.to_i - item.processed_records.to_i
    entered = item.processed_records.to_i - item.duplicated_records.to_i
    return finding('import.contacts.ok', 'ok', "#{head}: entraron los #{entered} contactos", detail: split(item)) unless rejected.positive?

    found = rejected_finding('import.contacts.rejected', "#{head}: de #{item.total_records} filas entraron #{entered}; " \
                                                         "#{rejected} no", contact_reasons(item), 'contacts')
    Support::Finding.from_h(found.to_h.merge('detail' => [split(item), found.detail].compact.join(' ').presence))
  end

  # M0: las de antes de separar las cuentas no lo saben.
  def split(item)
    return if item.updated_records.nil?

    fresh = item.processed_records - item.updated_records - item.duplicated_records.to_i
    parts = { 'nuevos' => fresh, 'ya existían y se actualizaron' => item.updated_records,
              'venían repetidos en el archivo' => item.duplicated_records }
    "#{parts.filter_map { |text, count| "#{count} #{text}" if count.to_i.positive? }.join(' · ')}."
  end

  def contact_failed(item, head)
    if I18n.available_locales.any? { |locale| I18n.t('data_import.unreadable.ours', locale: locale) == item.processing_errors }
      return finding('import.contacts.failed', 'fail', "#{head} no terminó", detail: item.processing_errors, action: 'Levanta un caso a soporte.')
    end

    finding('import.contacts.failed', 'fail', "#{head} no se pudo leer", detail: item.processing_errors.presence, where: WHERE['contacts'],
                                                                         action: 'Guárdalo como CSV (UTF-8) con encabezados y súbelo de nuevo.')
  end

  def stuck(item, head)
    return if item.updated_at > STUCK.ago

    finding('import.contacts.stuck', 'warn', "#{head} sigue en proceso", detail: 'Lleva más de 30 minutos sin terminar.',
                                                                         action: 'Súbelo de nuevo; si vuelve a pasar, levanta un caso a soporte.')
  end

  # { motivo => [filas] } del CSV de rechazados (sus mismas columnas + «errors»).
  def contact_reasons(item)
    return {} unless item.failed_records.attached?

    rows = CSV.parse(item.failed_records.download.force_encoding('UTF-8').delete_prefix("\xEF\xBB\xBF"), headers: true).first(MAX_ROWS)
    group(rows.each_with_index.flat_map { |row, index| row['errors'].to_s.split(', ').map { |reason| [reason, row_label(row, index)] } })
  rescue StandardError
    {}
  end

  def row_label(row, index) = row['name'].presence || row['email'].presence || row['phone_number'].presence || "fila #{index + 2}"

  # [[motivo, fila], …] → { motivo => [filas] }
  def group(pairs) = pairs.group_by(&:first).transform_values { |list| list.map(&:last) }

  # ---- cobranza ----
  def receivables_findings
    last = @account.receivable_imports.where(created_at: RECENT.ago..).order(created_at: :desc).first
    [unreadable('receivable_import', 'receivables', 'Tu último archivo de cartera', last&.created_at), (receivable_import(last) if last)].compact
  end

  def receivable_import(item)
    stats = item.stats.to_h
    errors = Array(stats['errors']).reject { |error| error['duplicate'] }
    return finding('import.receivables.ok', 'ok', "#{receivable_head(item)}: entraron las #{stats['valid']} filas") if errors.empty?

    rejected_finding('import.receivables.rejected', "#{receivable_head(item)}: de #{stats['rows']} filas entraron " \
                                                    "#{stats['valid']}; #{stats['rows'].to_i - stats['valid'].to_i} no",
                     group(errors.map { |error| [error['reason'].to_s, "fila #{error['row']}"] }), 'receivables')
  end

  def receivable_head(item) = "La cartera del #{at(item.created_at)}#{" («#{item.source_ref}»)" if item.source_ref.present?}"

  # ---- demo ----
  def demo_findings = [unreadable('demo_import', 'demo', 'Tu última demo', nil)].compact

  # El último error (archivo que no se leyó, demo que se deshizo) si es más nuevo que lo último que sí entró.
  def unreadable(status_kind, kind, what, last_at)
    status = Support::ResourceStatus.read(status_kind, @account.id)
    return unless status && status['last_error_at'].to_s > [status['last_ok_at'], last_at&.iso8601].compact.max.to_s

    finding("import.#{kind}.failed", 'fail', "#{what} no entró (#{at(status['last_error_at'])})",
            detail: "#{"«#{status['context']}»: " if status['context']}#{status['error']}",
            action: kind == 'demo' ? 'No se creó nada: corrige lo que dice y vuelve a importarla.' : 'Corrige lo que dice y súbelo de nuevo.',
            where: WHERE[kind])
  end

  # Agrupado por motivo, los más frecuentes primero, con algunas filas de ejemplo.
  def rejected_finding(code, title, reasons, kind)
    top = reasons.sort_by { |_reason, rows| -rows.size }.first(4)
    detail = top.map { |reason, rows| "#{reason}: #{rows.size} (#{rows.first(3).join(', ')}#{', …' if rows.size > 3})" }.join(' · ')
    finding(code, 'warn', title, detail: detail.presence, where: WHERE[kind],
                                 action: 'Corrige esas filas en tu archivo y súbelo de nuevo (las que ya entraron no se duplican).')
  end

  def finding(code, status, title, **opts) = Support::Finding.new(code: code, status: status, title: title, **opts.slice(:detail, :action, :where))
end
