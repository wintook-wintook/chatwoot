# Soporte · G1, paso 5: qué hizo de verdad, según la traza que quedó en su respuesta (1.0 content_attributes['traza'],
# 2.0 ['motor2']). Comprobado: que buscó y no encontró. Que el dato de la fuente esté mal solo se sospecha: nadie sin IA
# sabe cuál es el bueno; se dice de dónde salió para que la persona lo revise.
class Support::TurnReview::Reading
  WRONG = /precio|cost[oó]|cuest|dato|equivoc|\bmal\b|incorrect|viej|inventa|err[oó]ne|no\s+es\s+(?:cierto|correct)|desactualiz/i
  KNOWLEDGE_WHERE = 'Bases de conocimiento'.freeze
  SHOWN = 3

  def initialize(turn)
    @turn = turn
    @trace = turn.trace
  end

  def call
    return [] if @turn.reply.nil?
    return [no_trace] if @trace.except('engine').blank?

    (@trace['engine'] == '2' ? two : one).compact
  end

  private

  def build(...) = Support::TurnReview.finding(...)

  def no_trace = build('none.no_trace', 'unknown', 'Esa respuesta no guardó de dónde salió', detail: 'No se puede saber qué consultó.')

  # ---- 1.0 ----
  def one = [route_one, found_one, removed]

  def route_one
    name = @trace.dig('ruta', 'nombre')
    where = Support::TurnReview.agent_where(@turn.template)
    action = 'Agrega a la descripción de la ruta correcta las palabras que usó el cliente.'
    case @trace.dig('ruta', 'como')
    when 'por_defecto'
      build('setup.default_route', 'warn', "No reconoció el tema y usó la ruta por defecto, «#{name}»", action: action, where: where)
    when 'sin_ruta'
      build('setup.no_route', 'warn', 'El mensaje no cayó en ninguna ruta del agente', action: action, where: where)
    end
  end

  def found_one
    chosen = @trace['seleccion'].to_h
    return not_in_source(chosen['falta']) if chosen['ninguna']
    return not_in_source if @trace['camino'] == 'conversacional' && @turn.route&.source?

    titles = Array(chosen['escogidas']).presence || Array(@trace['fragmentos'])
    check_source(titles.filter_map { |item| item['titulo'].presence })
  end

  def removed
    invented = Array(@trace.dig('datos_quitados', 'inventados'))
    return if invented.empty?

    build('knowledge.not_in_sources', 'warn', "Dio datos que no están en sus fuentes: #{invented.first(SHOWN).join(', ')}",
          action: 'Agrega ese dato a la fuente que consulta el agente.', where: KNOWLEDGE_WHERE)
  end

  # ---- 2.0 ----
  def two
    sources = Array(@trace['sources'])
    return [] if sources.empty?

    useful = sources.select { |source| Array(source['found']).any? }
    [useful.empty? ? not_in_source : check_source(useful.filter_map { |source| source['name'] })]
  end

  # ---- los dos ----
  def not_in_source(lacking = nil)
    build('knowledge.not_found', stale? ? 'warn' : 'fail', 'Buscó en sus fuentes y no encontró la respuesta',
          detail: lacking.present? ? "Le faltó: #{lacking.to_s.squish.truncate(200)}." : 'Contestó sin un dato de tus fuentes.',
          action: 'Agrega esa información a la fuente que consulta el agente.', where: KNOWLEDGE_WHERE)
  end

  # Buscó en una copia anterior: el dato pudo estar ya en el archivo.
  def stale? = Support::TurnReview::SourceState.new(@turn).call.any?

  def check_source(titles)
    return if titles.empty? || !@turn.about.match?(WRONG)

    names = titles.uniq.first(SHOWN).map { |title| "«#{title}»" }.join(', ')
    build('knowledge.check_source', 'warn', "Contestó con lo que dice #{names}",
          detail: ['Si ahí está viejo o equivocado, así lo va a decir.', *audit].join(' '), action: 'Revisa ese contenido y corrígelo.',
          where: KNOWLEDGE_WHERE)
  end

  # Lo que la auditoría de predefinidas ya tiene abierto de ellas (contradicción, duplicada…).
  def audit = AgentTester::Trace.canned_warnings(@trace, @turn.account).map { |title, note| "«#{title}»: #{note}." }
end
