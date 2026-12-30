# GO2 (docs/dali_terceros_y_correo_plan.md §6): le pregunta a Google en ese momento, solo para leer y con la conexión de QUIEN PREGUNTA (T-D13); la de
# un compañero no se usa. Lo que conteste queda guardado como cuando se abre el calendario (Support::ResourceStatus 'google').
#   live = Support::GoogleLive.new(integration)
#   live.calendars        → sus calendarios en Google, o nil si falló
#   live.shared(email)    → { code:, access_role: } del calendario de un compañero, o nil
#   live.file(source)     → datos del archivo de una fuente, o el tipo de error (GoogleErrorReason) como símbolo
class Support::GoogleLive
  TIMEOUT = 8

  def initialize(integration)
    @integration = integration
  end

  def calendars
    @calendars ||= Timeout.timeout(TIMEOUT) { service.list_calendars }.tap { Support::ResourceStatus.ok!('google', @integration.id) }
  rescue StandardError => e
    failed(e)
  end

  def shared(email)
    now = Time.current
    result = Timeout.timeout(TIMEOUT) { service.list_shared_events(calendar_id: email, time_min: now, time_max: now + 1.minute) }
    result if [200, 404].include?(result[:code])
  rescue StandardError => e
    failed(e)
  end

  def file(source)
    klass = source.source_type == 'google_sheet' ? GoogleSheetsService : GoogleDocsService
    Timeout.timeout(TIMEOUT) { klass.new(@integration).file_metadata(source.config['file_id']) }
  rescue StandardError => e
    GoogleErrorReason.kind(e.message) || :down
  end

  private

  def service = @service ||= GoogleCalendarService.new(@integration)

  def failed(error)
    Support::ResourceStatus.error!('google', @integration.id, error.message)
    nil
  end
end
