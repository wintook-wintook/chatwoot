# Investigador de soporte · F6: las únicas herramientas que tiene el modelo. Ninguna escribe, envía ni llama afuera.
#   Toolbox.new(investigation).call('read_rows', { 'table' => 'messages', … }) → texto JSON para el modelo
# La empresa sale de la investigación (del caso); si el modelo manda otra, no hay dónde ponerla. Cada llamada gasta un paso y queda en la
# bitácora (SupportInvestigationStep), también las negadas.
class Support::Investigator::Toolbox
  OUTPUT_MAX = 12_000
  TEXT_MAX = 600
  FILTER = { type: 'object', properties: { column: { type: 'string' }, op: { type: 'string', enum: Support::Investigator::Database::OPS },
                                           value: { type: %w[string number boolean array null], items: { type: 'string' } } },
             required: %w[column op] }.freeze
  # nombre => [para qué, parámetros, obligatorios]
  TOOLS = {
    'list_tables' => ['Tablas que puedes leer. Con table, sus columnas y los valores de sus estados.', { table: { type: 'string' } }, []],
    'read_rows' => ['Lee renglones de una tabla, solo de la empresa del caso. order: columna, o -columna para del más nuevo al más viejo.',
                    { table: { type: 'string' }, columns: { type: 'array', items: { type: 'string' } }, where: { type: 'array', items: FILTER },
                      order: { type: 'string' }, limit: { type: 'integer' } }, %w[table]],
    'count_rows' => ['Cuenta renglones, si quieres agrupados por una columna.',
                     { table: { type: 'string' }, where: { type: 'array', items: FILTER }, group_by: { type: 'string' } }, %w[table]],
    'failed_jobs' => ['Trabajos en segundo plano de esa empresa que fallaron.', { name: { type: 'string' } }, []],
    'search_code' => ['Busca un texto en el código del sistema.', { query: { type: 'string' }, folder: { type: 'string' } }, %w[query]],
    'read_code' => ['Lee un archivo del código, por partes.', { path: { type: 'string' }, from: { type: 'integer' } }, %w[path]]
  }.freeze

  def self.definitions
    TOOLS.map do |name, (description, properties, required)|
      { type: 'function', name: name, description: description, strict: false,
        parameters: { type: 'object', properties: properties, required: required, additionalProperties: false } }
    end
  end

  # Lo que sí se leyó: la nota solo cita esto (Support::Investigator::Note).
  attr_reader :rows_read, :files_read

  def initialize(investigation)
    @rows_read = Set.new
    @files_read = Set.new
    @investigation = investigation
    @account = investigation.account
  end

  def call(name, args)
    @investigation.spend_step!
    args = args.to_h.stringify_keys.slice(*TOOLS[name].to_a[1].to_h.keys.map(&:to_s))
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    status, result = attempt(name, args)
    output = shorten(result)
    log(name, args, status, output, started)
    output
  end

  private

  def attempt(name, args)
    raise Support::Investigator::Denied, 'Esa herramienta no existe.' unless TOOLS.key?(name)

    ['ok', send("run_#{name}", **args.symbolize_keys)]
  rescue Support::Investigator::Denied => e
    ['denied', { error: e.message }]
  rescue Support::Investigator::NotReady
    raise
  rescue StandardError => e
    # El mensaje original puede traer datos: al modelo solo le llega qué clase de error fue.
    Rails.logger.warn("[investigador] #{name}: #{e.class}")
    ['error', { error: "No se pudo leer (#{e.class})." }]
  end

  def database = @database ||= Support::Investigator::Database.new(@account)
  def source = @source ||= Support::Investigator::SourceCode.new
  def redact(value) = Support::Investigator::Redactor.data(value)

  def run_list_tables(table: nil)
    return Support::Investigator::Catalog.all.transform_values(&:about) if table.blank?

    entry = Support::Investigator::Catalog.fetch(table)
    { tabla: entry.name, que_es: entry.about, columnas: entry.columns,
      estados: Support::Investigator::Catalog.enums(entry.name).slice(*entry.columns).transform_values(&:keys) }
  end

  def run_read_rows(**args)
    rows = database.rows(**args)
    rows.each { |row| @rows_read << [args[:table].to_s, row['id']] }
    { renglones: redact(rows).map { |row| row.transform_values { |value| short(value) } } }
  end

  def run_count_rows(**args) = { total: redact(database.count(**args)) }
  def run_failed_jobs(**args) = redact(Support::Investigator::FailedJobs.new(@account).call(**args))

  def run_search_code(**args) = source.search(**args).tap { |found| @files_read.merge(found[:resultados].pluck(:archivo)) }
  def run_read_code(**args) = source.read(**args).tap { |found| @files_read << found[:archivo] }

  def short(value) = value.is_a?(String) ? value.truncate(TEXT_MAX) : value

  def shorten(result)
    text = result.to_json
    return text if text.length <= OUTPUT_MAX

    { recortado: 'Era demasiado: pide menos renglones, menos columnas u otra parte.', parte: text.first(OUTPUT_MAX) }.to_json
  end

  def log(name, args, status, output, started)
    elapsed = ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - started) * 1000).round
    @investigation.steps.create!(tool: name.to_s.first(60), params: redact(args), status: status, output_chars: output.length, duration_ms: elapsed)
  end
end
