# Investigador de soporte · F6: las únicas herramientas que tiene el modelo. Ninguna escribe ni envía; solo agent_repeat usa la IA del agente.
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
    'revisar' => ['Las revisiones de Dali, con los permisos de quien reportó. Le preguntan en vivo a Meta y a los demás canales: es lo único ' \
                  'que dice cómo está conectado un número o una página HOY. revision: channel (con inbox, a fondo), message (envíos fallidos), ' \
                  'campaign, automation, permission (no lo ve o no lo deja), screen (errores que vio), system (colas y fallas nuestras), ' \
                  'knowledge, files, calendar, import, access, module_rules, conversation, scheduled, visibility, ai_agent, general. ' \
                  'Cítalas en evidencia por su code.',
                  { revision: { type: 'string', enum: Support::Investigator::DaliChecks::CHECKS }, **Support::Investigator::DaliChecks::PARAMS },
                  %w[revision]],
    'list_tables' => ['Tablas que puedes leer. Con table, sus columnas y los valores de sus estados.', { table: { type: 'string' } }, []],
    'read_rows' => ['Lee renglones de una tabla, solo de la empresa del caso. order: columna, o -columna para del más nuevo al más viejo.',
                    { table: { type: 'string' }, columns: { type: 'array', items: { type: 'string' } }, where: { type: 'array', items: FILTER },
                      order: { type: 'string' }, limit: { type: 'integer' } }, %w[table]],
    'count_rows' => ['Cuenta renglones, si quieres agrupados por una columna.',
                     { table: { type: 'string' }, where: { type: 'array', items: FILTER }, group_by: { type: 'string' } }, %w[table]],
    'failed_jobs' => ['Trabajos en segundo plano de esa empresa que fallaron.', { name: { type: 'string' } }, []],
    'agent_turn' => ['Por qué un agente IA no hizo lo que debía en un mensaje: si le tocaba, si tronó algo, si se lee lo escrito, si sabe hacerlo ' \
                     'y qué hizo (traza). Empieza por aquí si el problema es de un agente. message: id del mensaje. about: de qué se queja.',
                     { conversation: { type: 'integer' }, message: { type: 'integer' }, about: { type: 'string' } }, %w[conversation]],
    'agent_repeat' => ['Le hace al agente la misma pregunta 3 veces, sin mandar ni guardar nada. Solo si agent_turn no dio una causa comprobada. ' \
                       'message: el mismo id que revisaste.', { conversation: { type: 'integer' }, message: { type: 'integer' } }, %w[conversation]],
    'agent_config' => ['Cómo está armado un agente: Entrenamiento (1.0, por partes: from es la línea) o ficha (2.0), y qué sabe hacer. Con ' \
                       'conversation, el que usó esa conversación.',
                       { agent: { type: 'integer' }, conversation: { type: 'integer' }, from: { type: 'integer' } }, []],
    'agent_version_at' => ['Cómo estaba el Entrenamiento (1.0) o la ficha (2.0) de un agente en una fecha (at, UTC), y qué cambió después y cuándo.',
                           { agent: { type: 'integer' }, at: { type: 'string' }, from: { type: 'integer' } }, %w[agent at]],
    'internal_errors' => ['Errores internos del sistema en esa empresa (14 días), con el archivo y la línea.',
                          { conversation: { type: 'integer' } }, []],
    'search_code' => ['Busca un texto en el código del sistema.', { query: { type: 'string' }, folder: { type: 'string' } }, %w[query]],
    'read_code' => ['Lee un archivo del código, por partes.', { path: { type: 'string' }, from: { type: 'integer' } }, %w[path]]
  }.freeze

  def self.definitions(names = TOOLS.keys)
    TOOLS.slice(*names).map do |name, (description, properties, required)|
      { type: 'function', name: name, description: description, strict: false,
        parameters: { type: 'object', properties: properties, required: required, additionalProperties: false } }
    end
  end

  # Lo que sí se leyó: la nota solo cita esto (Support::Investigator::Note).
  attr_reader :rows_read, :files_read, :lines_read

  def initialize(investigation)
    @rows_read = Set.new
    @files_read = Set.new
    @lines_read = Set.new
    @investigation = investigation
    @account = investigation.account
  end

  def reach = @reach ||= Support::Investigator::Reach.new(@investigation)
  def definitions = self.class.definitions(reach.tools)

  def call(name, args)
    @investigation.spend_step!
    args = args.to_h.stringify_keys.slice(*TOOLS[name].to_a[1].to_h.keys.map(&:to_s))
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    status, result = attempt(name, args)
    output = shorten(result)
    log(name, args, status, output, started)
    output
  end

  def agents
    @agents ||= Support::Investigator::AgentTools.new(@account, seen_row: ->(table, id) { @rows_read << [table, id] }, seen_line: method(:saw_line))
  end

  def dali = @dali ||= Support::Investigator::DaliChecks.new(@account, @investigation.reported, admin_fallback: !@investigation.from_chat?)
  delegate :codes_read, :problems_read, :problem_texts, to: :dali

  # ¿Leyó algo de un agente? Entonces «es del código» pide haber revisado su mensaje (Support::Investigator::Verdict).
  def agent_read? = @agent_read == true

  private

  def attempt(name, args)
    raise Support::Investigator::Denied, 'Esa herramienta no existe.' unless TOOLS.key?(name)
    raise Support::Investigator::Denied, 'Esa herramienta no se puede usar en esta investigación.' unless reach.allows?(name)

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

  # Las revisiones usan los permisos y los modelos del sistema: aquí la base tampoco deja escribir.
  def run_revisar(revision: nil, **args)
    @agent_read = true if Support::Investigator::DaliChecks::ABOUT_AGENTS.include?(revision)
    look { dali.call(revision: revision, **args) }
  end

  def run_agent_turn(**args) = agent(:turn, **args)
  def run_agent_repeat(**args) = agent(:repeat, **args)
  def run_agent_config(**args) = agent(:config, **args)
  def run_agent_version_at(**args) = agent(:version_at, **args)
  def run_internal_errors(**args) = look { agents.errors(**args) }

  def agent(tool, **args)
    @agent_read = true
    look { agents.public_send(tool, **args) }
  end

  # Estas leen con los modelos del sistema, no con el rol de solo lectura: aquí la base no deja escribir.
  def look(&) = redact(ActiveRecord::Base.while_preventing_writes(&).as_json)

  def run_search_code(**args) = source.search(**args).tap { |found| found[:resultados].each { |hit| saw_line(hit[:archivo], hit[:linea]) } }

  def run_read_code(**args)
    source.read(**args).tap { |found| found[:texto].lines.each_index { |i| saw_line(found[:archivo], found[:desde] + i) } }
  end

  def saw_line(file, line)
    @files_read << file
    @lines_read << [file, line.to_i]
  end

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
