# A2 (docs/dali_terceros_y_correo_plan.md §7): lo que el Probador ya sabe de una respuesta. Solo lee y no gasta IA: el 👎 (qué debió
# responder), el diagnóstico del entrenador y si al repetir la prueba ya salió bien.
#   facts      lo que marcó la persona y cómo va
#   diagnosis  lo que cree el entrenador. Es sospecha: si algo se comprobó sin IA, manda eso (T-D24) y no se usa
class Support::TurnReview::TesterMark
  WHERE = 'Agentes IA › Probador › Revisión'.freeze
  QUOTE = 200
  CLOSED = %w[passed dismissed].freeze
  # diagnosis['kind'] → [tipo y motivo, lo más probable]
  LIKELY = {
    'prompt' => ['setup.tester_prompt', 'le falta una indicación'],
    'model' => ['setup.tester_model', 'no siguió una indicación que ya tiene'],
    'content' => ['knowledge.tester_content', 'su fuente no tiene bien ese dato'],
    'search' => ['knowledge.tester_search', 'el dato sí está, pero la búsqueda no lo encontró'],
    'category' => ['knowledge.tester_category', 'usó una respuesta que era de otro tema'],
    'where' => ['knowledge.tester_where', 'buscó en otra de sus fuentes'],
    'engine' => ['limit.tester_engine', 'se le pidió algo que el agente no hace']
  }.freeze
  SOURCE_PREFIX = /\AEs (?:de|del)\s[^:]{1,40}:\s*/

  # El último 👎 sin corregir de la plática: de ese se habla si no señaló un mensaje.
  def self.open_message(conversation)
    return unless Support::TesterTalks.tester?(conversation)

    AgentTestLog.open_review.where(account_id: conversation.account_id, conversation_id: conversation.id).order(:id).last&.message_id
  end

  def self.likely(log) = LIKELY[log.kind == 'prompt' && log.diagnosis.to_h['already'] ? 'model' : log.kind]

  def initialize(turn, zone: Time.zone)
    @turn = turn
    @zone = zone
  end

  def tester? = Support::TesterTalks.tester?(@turn.conversation)
  def rated? = logs.any?
  def unrated? = @turn.reply.present? && tester? && !rated?
  def note = logs.filter_map(&:note).first

  # Ya se corrigió, o quien revisa dijo que no era error: no hay causa que buscar.
  def closed? = rated? && logs.all? { |log| CLOSED.include?(log.status) }

  def facts = rated? ? [expected, progress, question].compact : []

  def diagnosis
    return [] if closed?

    logs.reject { |log| CLOSED.include?(log.status) }.filter_map { |log| likely(log) }.uniq(&:code)
  end

  def unrated
    build('none.tester_unrated', 'unknown', 'Esa respuesta del Probador no está calificada',
          action: 'Márcala con 👎 y escribe qué debió responder: con eso se compara.', where: 'Agentes IA › Probador')
  end

  # A quien solo prueba, igual que en el Probador.
  def for_reviewer
    build('none.tester_review', 'unknown', 'La causa la revisa quien puede cambiar los agentes',
          action: 'Pídele que vea esa plática en la pestaña «Revisión».', where: WHERE)
  end

  private

  def build(...) = Support::TurnReview.finding(...)
  def quote(text) = "«#{text.to_s.squish.truncate(QUOTE)}»"
  def at(time) = Time.zone.parse(time.to_s).in_time_zone(@zone).strftime('%d/%m a las %H:%M')

  def logs
    @logs ||= @turn.reply ? AgentTestLog.where(account_id: @turn.account.id, message_id: @turn.reply.id).order(:id).to_a : []
  end

  def expected
    log = logs.last
    detail = ["Contestó: #{quote(log.reply)}.", "Debió responder: #{quote(log.feedback)}.", (["Qué estuvo mal: #{quote(note)}."] if note)]
    build('none.tester_expected', 'ok', 'En el Probador la marcaron con 👎', detail: detail.flatten.compact.join(' '))
  end

  def progress
    log = logs.last
    case log.status
    when 'passed' then build('none.tester_passed', 'ok', "Ya se corrigió: al repetir la prueba salió bien#{retest_at(log)}")
    when 'dismissed' then build('none.tester_dismissed', 'ok', 'Quien revisa dijo que no es error', detail: log.dismissed_reason.presence)
    when 'retesting' then build('none.tester_retesting', 'ok', 'La prueba se está repitiendo ahora')
    when 'failing'
      build('none.tester_failing', 'warn', "Se intentó corregir y sigue fallando#{retest_at(log)}", detail: log.retest['reason'].presence,
                                                                                                    where: WHERE)
    else build('none.tester_diagnosing', 'ok', 'El entrenador todavía la está revisando') if log.diagnosing?
    end
  end

  def retest_at(log) = log.retest['at'].present? ? " (#{at(log.retest['at'])})" : ''

  def question
    asked = logs.find { |log| log.kind == 'question' }
    asked && build('none.tester_question', 'ok', 'Al entrenador le falta un dato para saber la causa', detail: asked.diagnosis['text'].presence)
  end

  def likely(log)
    code, text = self.class.likely(log)
    return if code.nil?

    build(code, 'warn', "Lo más probable: #{text}", detail: "#{explain(log)} Lo dice el entrenador del Probador; no está comprobado.",
                                                    action: action(log), where: WHERE)
  end

  def explain(log)
    said = log.diagnosis.to_h
    return "#{said['what'].to_s.squish.delete_suffix('.').upcase_first}." if log.kind == 'engine'

    text = said['text'].to_s.sub(SOURCE_PREFIX, '').squish.upcase_first
    proposal = said['suggestion'].presence || said['add'].presence
    [text, ("Propuesta: #{quote(proposal)}." if proposal)].compact_blank.join(' ')
  end

  def action(log)
    return 'Ya quedó registrado y lo revisa el equipo de Kontrolya.' if log.kind == 'engine'

    log.agent_test_case_id ? 'Corrígelo y pulsa «Corregido · probar de nuevo» en esa respuesta.' : 'Corrígelo y prueba de nuevo en una plática nueva.'
  end
end
