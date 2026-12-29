# Soporte: configuración o código · G0 (docs/soporte_configuracion_o_codigo_plan.md §4): captura un error interno con su línea.
#   Support::InternalErrors.record(e, source: 'agent_1')                    se perdió el turno
#   Support::InternalErrors.record(e, source: 'agent_2', level: 'warning')  hubo plan B
#   Support::InternalErrors.note('OpenAI HTTP 401', source: 'agent_2')      falla sin excepción
# Nunca truena ni detiene lo que estaba pasando. Se guarda por la cola (Support::RecordInternalErrorJob), fuera de la
# transacción del turno: si esa se deshace, el error se queda, y si no se puede guardar, el turno sigue.
module Support::InternalErrors
  FRAMES = 8
  MESSAGE_MAX = 300
  PER_ERROR = 100 # al mismo error en la misma línea, por hora
  CAPTURE = :support_internal_errors_capture
  PER_HOUR = 1_000 # todos juntos: una caída general no llena la cola ni la base
  # Los que solo envuelven o capturan: no dicen dónde falló.
  WRAPPERS = %r{\A(app/controllers/concerns/(support_error_capture|request_exception_handler)|app/services/support/(internal_errors|error_context)|
                 app/jobs/application_job|lib/chatwoot_exception_tracker|config/)}x
  # Su mensaje repite el texto que no pudieron leer.
  ECHOES = %w[JSON::ParserError Psych::SyntaxError Encoding::UndefinedConversionError Encoding::InvalidByteSequenceError].freeze

  module_function

  def record(error, source:, level: 'error', place: nil, **ids)
    return unless error.is_a?(Exception) && !recorded?(error)

    mark(error)
    save(ids: Support::ErrorContext.of(error).merge(ids.compact), source: source, level: level, place: place, error_class: error.class.name,
         message: message_of(error), frames: frames_of(error.backtrace))
  rescue StandardError => e
    Rails.logger.warn("[support] no se capturó el error interno: #{e.class}")
    nil
  end

  def note(name, source:, level: 'error', message: nil, **ids)
    save(ids: Support::ErrorContext.current.merge(ids.compact), source: source, level: level, place: nil, error_class: name,
         message: message && clean(message), frames: frames_of(caller))
  rescue StandardError => e
    Rails.logger.warn("[support] no se capturó la falla: #{e.class}")
    nil
  end

  # config.error_handlers de Sidekiq: todo trabajo que truena, en cada intento.
  def from_sidekiq(error, context)
    job = context.to_h[:job].to_h
    name = job['wrapped'].presence || job['class']
    return if name == 'Support::RecordInternalErrorJob'

    account = Support::ErrorContext.of(error)[:account_id] || Support::JobAccounts.new.only(job['args'])
    record(error, source: 'job', place: name, account_id: account)
  rescue StandardError => e
    Rails.logger.warn("[support] no se capturó el error del trabajo: #{e.class}")
    nil
  end

  # El mismo error pasa por varios puntos (el motor, el rastreador, Sidekiq): cuenta una vez.
  def recorded?(error) = error.instance_variable_defined?(:@support_recorded)
  def mark(error) = error.frozen? || error.instance_variable_set(:@support_recorded, true)

  # Lo que falle adentro no se guarda: se regresa. Para probar un agente en seco (Support::Investigator::Repeat).
  def capture
    before = Thread.current[CAPTURE]
    caught = Thread.current[CAPTURE] = []
    yield
    caught
  ensure
    Thread.current[CAPTURE] = before
  end

  def save(ids:, **attrs)
    if Thread.current[CAPTURE]
      Thread.current[CAPTURE] << attrs
      return
    end

    site = Digest::SHA256.hexdigest([attrs[:error_class], attrs[:source], attrs[:place], attrs[:frames].first, GIT_HASH].join('|')).first(32)
    return unless room?(site)

    ids = ids.slice(*Support::ErrorContext::KEYS)
    fingerprint = Digest::SHA256.hexdigest([site, *ids.values_at(*Support::ErrorContext::KEYS)].join('|'))
    Support::RecordInternalErrorJob.perform_later(attrs.merge(ids, fingerprint: fingerprint, app_version: GIT_HASH, first_at: Time.current))
    true
  end

  def room?(site)
    hour = Time.current.utc.strftime('%Y%m%d%H')
    count("#{hour}:#{site}") <= PER_ERROR && count(hour) <= PER_HOUR
  end

  def count(key)
    name = "SUPPORT_INTERNAL_ERRORS:#{key}"
    Redis::Alfred.set(name, 0, nx: true, ex: 2.hours.to_i)
    Redis::Alfred.incr(name)
  end

  # Solo líneas nuestras. La carpeta de la aplicación se quita.
  def frames_of(backtrace)
    root = "#{Rails.root}/" # rubocop:disable Rails/FilePath
    lines = Array(backtrace).filter_map { |line| line.delete_prefix(root) if line.start_with?(root) }
    lines.reject { |line| line.match?(WRAPPERS) || line.start_with?('vendor/', 'node_modules/') }.first(FRAMES).map { |line| tidy(line) }
  end

  def tidy(line) = line.sub(/:in [`'](.+)'\z/, ' \1').first(200)

  def message_of(error)
    return if ECHOES.include?(error.class.name)

    clean(error.message)
  end

  # Solo el primer renglón (los de la base siguen con la consulta y los datos), sin el contenido de los objetos ni textos
  # entre comillas, y con correos, teléfonos y llaves tapados.
  def clean(text)
    line = text.to_s.scrub.lines.first.to_s.strip
    line = line.gsub(/#<([\w:]+)[^\n]*>/, '#<\1>').gsub(/"[^"]*\s[^"]*"/, '"…"')
    Support::Investigator::Redactor.text(line).truncate(MESSAGE_MAX).presence
  end
end
