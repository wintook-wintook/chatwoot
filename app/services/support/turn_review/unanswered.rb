# A1 (docs/dali_terceros_y_correo_plan.md §7): lo que el agente no pudo contestar en 7 días, junto por tema y separando «no estaba en sus
# fuentes» de «la fuente falló». Sale de la traza de cada respuesta; sin IA. Solo mira las últimas SCANNED respuestas y lo dice si no alcanzó.
class Support::TurnReview::Unanswered
  RECENT = 7.days
  SCANNED = 400
  REVIEWED = 60
  SHOWN = 3
  QUOTE = 80

  def initialize(agent)
    @agent = agent
  end

  def call
    failed, missing = turns.partition { |turn| source_failed?(turn) }
    [failed_finding(failed), missing_finding(missing)].compact
  end

  private

  def build(...) = Support::TurnReview.finding(...)

  # Un tema por pregunta: si insiste en la misma conversación, cuenta una vez.
  def turns
    @turns ||= replies.lazy.map { |message| Support::TurnReview::Turn.new(message.conversation, message_id: message.id) }
                      .select { |turn| turn.incoming && turn.without_data? }.first(REVIEWED)
                      .uniq { |turn| [turn.conversation.id, topic(turn)] }
  end

  # Las del Probador no son de clientes.
  def replies
    talks = ContactTracking.where(account_id: @agent.account_id, tracking_template_id: @agent.id).where.not(conversation_id: nil)
    Message.where(account_id: @agent.account_id, created_at: RECENT.ago.., message_type: :outgoing, private: false,
                  conversation_id: talks.select(:conversation_id))
           .includes(:conversation).reorder(id: :desc).limit(SCANNED)
           .select { |message| searched?(message) && !Support::TesterTalks.tester?(message.conversation) }
  end

  # Solo si buscó: un saludo sin fuentes no es una pregunta sin contestar.
  def searched?(message)
    trace = AgentTester::Trace.normalize(message.content_attributes.to_h)
    trace['engine'] == '2' ? trace['sources'].present? : trace.present?
  end

  def source_failed?(turn) = Support::TurnReview::SourceState.new(turn).call.any?

  def topic(turn)
    return turn.trace.dig('ruta', 'nombre') || 'sin ruta' if turn.engine == '1'

    Array(turn.trace['sources']).pluck('name').compact.first || 'sin fuente'
  end

  def failed_finding(found)
    return if found.empty?

    build('provider.unanswered_failed', 'warn', "#{count(found)} sin contestar en 7 días porque su fuente no se pudo leer",
          detail: by_topic(found), action: 'Arregla la conexión de esa fuente: no hace falta agregarle información.', where: 'Bases de conocimiento')
  end

  def missing_finding(found)
    return if found.empty?

    build('knowledge.unanswered', 'warn', "#{count(found)} sin contestar en 7 días porque el dato no estaba en sus fuentes",
          detail: by_topic(found), action: 'Agrega esa información a la fuente que consulta el agente.', where: 'Bases de conocimiento')
  end

  def count(found) = "#{found.size} #{found.size == 1 ? 'pregunta' : 'preguntas'}"

  def by_topic(found)
    groups = found.group_by { |turn| topic(turn) }.sort_by { |_topic, turns| -turns.size }.first(SHOWN)
    "#{groups.map { |name, turns| "«#{name}»: #{turns.size} (#{lacking(turns.first)})" }.join(' · ')}."
  end

  # Lo que le faltó según la búsqueda; si no lo dice, en qué conversación verlo. Lo que escribió el cliente no se copia.
  def lacking(turn)
    lacked = turn.trace.dig('seleccion', 'falta').to_s.squish
    lacked.present? ? "faltó #{lacked.truncate(QUOTE)}" : "ver la conversación ##{turn.conversation.display_id}"
  end
end
