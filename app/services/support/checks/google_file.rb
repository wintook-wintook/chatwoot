# GO2 (docs/dali_terceros_y_correo_plan.md §6): el archivo de una fuente (Doc u Hoja), visto en ese momento.
#   Support::Checks::GoogleFile.new(source, integration:, zone:).findings
# ¿Sigue ahí? ¿Cambió después de la última sincronización? ¿La Hoja pasa de lo que se lee? Solo lee. integration: la conexión de quien
# pregunta; puede no tener acceso al archivo aunque la que lo sincroniza sí, y se dice así.
class Support::Checks::GoogleFile
  # GoogleSheetsService::DEFAULT_RANGE: hasta la columna Z y el renglón 2000 (el primero son los encabezados).
  MAX_ROWS = 1999
  MAX_COLUMNS = 26

  def initialize(source, integration:, zone: Time.zone)
    @source = source
    @integration = integration
    @zone = zone
  end

  def findings
    return [] unless Support::Checks::Knowledge::FILE_SOURCES.include?(@source.source_type)

    [cut_finding, *file_findings].compact
  end

  private

  def finding(key, status, title, **) = Support::Finding.new(code: "knowledge.source.#{key}", status: status, title: title, **)
  def at(time) = time.in_time_zone(@zone).strftime('%d/%m a las %H:%M')

  # Con las filas que se guardaron: si llenan lo que se lee, lo de más quedó fuera sin aviso.
  def cut_finding
    return if @source.source_type != 'google_sheet' || @source.config['sheet_range'].present?

    rows = @source.google_sheet_rows
    return unless rows.count >= MAX_ROWS || rows.first&.data.to_h.size >= MAX_COLUMNS

    finding('cut', 'warn', "«#{@source.name}» es más grande de lo que se lee",
            detail: 'Sin un rango elegido se lee hasta la columna Z y el renglón 2000: lo demás no lo sabe tu agente.',
            action: 'Pon el rango completo en la fuente, o divide la hoja en varias, y sincroniza de nuevo.')
  end

  def file_findings
    return [] if @integration.nil? || @source.config['file_id'].blank?

    data = Support::GoogleLive.new(@integration).file(@source)
    data.is_a?(Symbol) ? [error_finding(data)] : [trashed_finding(data), changed_finding(data)]
  end

  def error_finding(kind)
    if GoogleErrorReason.owner(kind) == :yours
      return finding('not_visible', 'unknown', 'Con tu cuenta de Google no pude abrir el archivo',
                     detail: 'Puede que solo lo vea la cuenta que conectó la fuente.', action: GoogleErrorReason.action(kind))
    end

    finding("google_#{kind}", 'warn', GoogleErrorReason.text(kind), action: GoogleErrorReason.action(kind))
  end

  def trashed_finding(data)
    return unless data['trashed']

    finding('trashed', 'fail', "El archivo de «#{@source.name}» está en la papelera de Google", action: 'Restáuralo en Drive antes de que se borre.')
  end

  def changed_finding(data)
    changed = data['modifiedTime'] && Time.zone.parse(data['modifiedTime'])
    return unless changed && @source.last_synced_at && changed > @source.last_synced_at

    finding('changed', 'warn', "El archivo de «#{@source.name}» cambió después de sincronizarlo",
            detail: "Cambió el #{at(changed)} y se sincronizó el #{at(@source.last_synced_at)}: lo nuevo todavía no lo sabe tu agente.",
            action: 'Dale «Sincronizar ahora».', fix: { key: 'knowledge_resync', params: { source_id: @source.id } })
  end
end
