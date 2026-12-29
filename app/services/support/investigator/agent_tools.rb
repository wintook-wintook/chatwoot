# Investigador de soporte · G2 (docs/soporte_configuracion_o_codigo_plan.md §3): lo que puede leer de un agente IA.
#   turn        los pasos 1 a 5 de un mensaje (Support::Checks::AgentTurn), con su traza y sus errores
#   config      cómo está armado; con conversation, lo que usó esa conversación (el 1.0 guarda su copia)
#   repeat      la misma pregunta 3 veces en seco (Support::Investigator::Repeat)
#   version_at  cómo estaba un día: el Entrenamiento (1.0) o la ficha (2.0, Support::Investigator::SheetVersions)
#   errors      los errores internos guardados, con su línea (SupportInternalError)
# Solo de la empresa del caso. Toolbox impide escribir y tapa los datos personales de lo que sale de aquí.
class Support::Investigator::AgentTools
  REPEATS_MAX = 2 # mensajes que se pueden repetir por investigación: gasta la IA de la empresa
  LIMIT = 20
  CANNED = 'canned_responses'.freeze
  CANNED_MAX = 3
  CANNED_CHARS = 1_500
  ERRORS = 'support_internal_errors'.freeze
  Turn = Struct.new(:verdict, :codes, :error_ids, :message_id, :stale_agent, keyword_init: true) do
    def proven?(kind) = verdict.to_h[:proven] && verdict[:kind] == kind

    # Sin causa a la vista, sin nada mal armado y sin sospecha de sus fuentes (el dato viejo está ahí, no en el código).
    # La copia vieja no cuenta: lo que se revisó es esa copia.
    def healthy?
      !verdict.to_h[:proven] && codes.none? { |code| code.match?(/\Aagent_turn\.(setup|limit|knowledge)\./) && code != 'agent_turn.setup.stale_copy' }
    end
  end

  # turns: los mensajes que ya revisó · our_errors: los que son falla nuestra, con su línea
  attr_reader :turns, :our_errors, :repeats

  # seen: se le avisa cada renglón (tabla, id) y cada línea (archivo, línea) que el modelo sí vio.
  def initialize(account, seen_row:, seen_line:)
    @account = account
    @seen_row = seen_row
    @seen_line = seen_line
    @turns = []
    @repeats = {}
    @versions_read = Set.new
    @our_errors = Set.new
  end

  def turn(conversation:, message: nil, about: nil)
    review = Support::Checks::AgentTurn.new(account: @account, user: admin.user, grant: Access::Grant.for(admin))
    report = review.call(conversation_id: conversation, message_id: message, about: about)
    rows = errors_of(review.turn)
    remember(review, report, rows)
    { veredicto: review.verdict, hallazgos: report.to_h['findings'], **turn_parts(review.turn), errores: rows.map { |row| error_line(row) } }
  rescue ArgumentError, ActiveRecord::RecordNotFound => e
    raise Support::Investigator::Denied, e.message
  end

  def repeat(conversation:, message: nil)
    turn = Support::TurnReview::Turn.new(find_conversation(conversation), message_id: message)
    id = turn.incoming&.id
    raise Support::Investigator::Denied, 'Ese mensaje ya se repitió.' if @repeats.key?(id)
    raise Support::Investigator::Denied, 'Ya se repitieron los mensajes que se pueden.' if @repeats.size >= REPEATS_MAX

    again = Support::Investigator::Repeat.new(turn)
    again.call.tap { @repeats[id] = again }
  end

  def config(conversation: nil, **args) = sheet.config(conversation: conversation && find_conversation(conversation), **args)
  def version_at(**args) = sheet.version_at(**args).tap { |found| @versions_read << args[:agent].to_i if found[:version] }

  # Sana la del día del mensaje: si la ficha 2.0 cambió después, lo que se revisó es la de hoy y hay que haber leído la de ese día.
  def healthy?(turn) = turn.healthy? && (turn.stale_agent.nil? || @versions_read.include?(turn.stale_agent))

  def errors(conversation: nil)
    rows = SupportInternalError.where(account_id: @account.id)
    rows = rows.where(conversation_id: find_conversation(conversation).id) if conversation
    { version_actual: GIT_HASH, errores: rows.order(last_at: :desc).limit(LIMIT).map { |row| error_line(row) }, en_total: rows.count }
  end

  private

  def remember(review, report, rows)
    @turns << Turn.new(verdict: review.verdict, codes: report.findings.map(&:code), error_ids: rows.map(&:id),
                       message_id: review.turn.incoming&.id,
                       stale_agent: (review.turn.template.id if sheet_since(review.turn)))
  end

  def saw(table, id) = id && @seen_row.call(table, id)

  # La revisión pide a nombre de quién se mira: el Administrador, que ve toda la empresa.
  def admin
    @admin ||= @account.account_users.administrator.order(:id).first || raise(Support::Investigator::Denied, 'La empresa no tiene Administrador.')
  end

  def find_conversation(number)
    @account.conversations.find_by(display_id: number) || raise(Support::Investigator::Denied, 'No encontré esa conversación (usa su display_id).')
  end

  def errors_of(turn) = turn.incoming ? Support::TurnReview::Errors.new(turn).rows : []

  def turn_parts(turn)
    { 'tracking_templates' => turn.template, 'contact_trackings' => turn.tracking }.compact.each { |table, row| saw(table, row.id) }
    [turn.incoming, turn.reply].compact.each { |message| saw('messages', message.id) }
    { **who(turn), mensaje_del_cliente: turn.incoming&.id, respuesta_del_agente: turn.reply&.id, traza: turn.trace,
                   ficha_cambio_despues: sheet_since(turn), respuestas_predefinidas: canned(turn).presence }.compact
  end

  def who(turn)
    template = turn.template
    { agente: template && { id: template.id, nombre: template.name, motor: turn.engine }, seguimiento: turn.tracking&.id }
  end

  # El 2.0 contesta con la ficha de hoy; el 1.0, con la copia del seguimiento (setup.stale_copy).
  def sheet_since(turn)
    return unless turn.incoming && turn.template && turn.engine == '2'

    Support::Investigator::SheetVersions.new(turn.template, seen_row: @seen_row).since(turn.starts_at, turn.reply&.created_at)
  end

  # El texto de las predefinidas que usó en ESE mensaje (las demás no se leen). En el 2.0 ya viene en la traza.
  def canned(turn)
    AgentTester::Trace.canned_fragments(turn.trace, @account).first(CANNED_MAX).map do |row|
      saw(CANNED, row.id)
      { tabla: CANNED, id: row.id, nombre: row.short_code, texto: row.content.to_s.truncate(CANNED_CHARS),
        cambio_despues: row.updated_at > (turn.reply || turn.incoming).created_at }
    end
  end

  def error_line(row)
    origin = Support::TurnReview::Errors.origin(row)
    @our_errors << row.id if origin == :ours && row.level == 'error'
    saw_error(row)
    { tabla: ERRORS, **row.slice(:id, :level, :source, :place, :error_class, :message, :message_id, :occurrences).symbolize_keys, de_quien: origin,
      cuando: row.last_at.utc.iso8601, lineas: row.frames, misma_version_que_hoy: row.app_version == GIT_HASH }.compact
  end

  def saw_error(row)
    saw(ERRORS, row.id)
    row.frames.filter_map { |frame| frame.match(/\A(\S+):(\d+)/) }.each { |found| @seen_line.call(found[1], found[2]) }
  end

  def sheet = @sheet ||= Support::Investigator::AgentSheet.new(@account, seen_row: @seen_row)
end
