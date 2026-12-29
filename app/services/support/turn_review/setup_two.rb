# Soporte · G1, paso 3 en el motor 2.0: el comprobador solo lee el 1.0; aquí se revisa la ficha: sus fuentes y los archivos
# de sus reglas. El 2.0 lee la ficha de hoy, no una copia.
class Support::TurnReview::SetupTwo
  def initialize(turn)
    @turn = turn
  end

  def call = @turn.template ? [gone_sources, empty_sources, missing_files].compact : []

  def config
    @config ||= @turn.tracking&.tracking_template ? Motor2::Config.for(@turn.tracking) : Motor2::Config.new(@turn.template)
  end

  private

  def build(...) = Support::TurnReview.finding(...)
  def where = Support::TurnReview.agent_where(@turn.template)
  def map = @map ||= Motor2::SourceMap.new(@turn.account)

  # Comprobada solo si contestó sin encontrar nada.
  def gone_sources
    count = map.missing(config.sources).size
    return if count.zero?

    build('setup.source_gone', @turn.reply && nothing_found? ? 'fail' : 'warn',
          "El agente tiene #{count == 1 ? 'una fuente que ya no existe o está apagada' : "#{count} fuentes que ya no existen o están apagadas"}",
          detail: 'Ahí ya no puede buscar.', action: 'Quítala de «Qué sabe» y marca la que la reemplaza, o vuelve a prenderla.', where: where)
  end

  def empty_sources
    names = map.entries(config.sources).select { |entry| entry[:empty] }.pluck(:name)
    return if names.empty?

    build('knowledge.source_empty', 'warn', "Sin contenido todavía: #{names.map { |name| "«#{name}»" }.join(', ')}",
          detail: 'El agente busca ahí y no encuentra nada.', action: 'Vuelve a sincronizar la fuente o agrégale contenido.',
          where: 'Bases de conocimiento')
  end

  def missing_files
    names = config.file_rules.keys - config.attachments.pluck(:name)
    return if names.empty?

    build('setup.file_missing', 'warn', "Sus reglas piden archivos que ya no tiene: #{names.join(', ')}",
          action: 'Vuelve a subir el archivo o quita la regla.', where: where)
  end

  def nothing_found? = Array(@turn.trace['sources']).none? { |source| Array(source['found']).any? }
end
