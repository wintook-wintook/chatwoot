# Soporte: configuración o código · G1 (docs/soporte_configuracion_o_codigo_plan.md §3): «mi agente IA no hizo X» en una
# conversación, sin IA. Va en orden y se detiene en la primera causa comprobada:
#   1 ¿le tocaba contestar?    Support::Checks::AiAgent
#   2 ¿tronó algo?             TurnReview::Errors
#   3 ¿se lee lo escrito?      TurnReview::LiteralFile · SetupOne (1.0) · SetupTwo (2.0)
#   4 ¿sabe hacerlo?           TurnReview::Abilities
#   5 ¿la fuente servía?       TurnReview::SourceState (solo si contestó sin el dato)
#   6 ¿qué hizo de verdad?     TurnReview::Reading
#   7 ¿ya cambió?              TurnReview::LaterChange (2.0)
# En una plática del Probador, además: qué se esperaba y qué cree el entrenador (TurnReview::TesterMark, A2).
#   check = Support::Checks::AgentTurn.new(account:, user:, grant:, zone:)
#   check.call(conversation_id: 407, message_id: nil, about: 'no agenda citas') → Support::Report
#   …call(…, guesses: false)  sin sospechas, solo la causa comprobada (cuando no se queja del agente)
#   check.verdict → { kind: 'setup', code: '…', proven: true }   el tipo es para soporte, no para el cliente (D7)
class Support::Checks::AgentTurn
  LAST_MESSAGE = %w[ai_agent.conversation.replied ai_agent.conversation.unanswered].freeze
  attr_reader :verdict, :turn

  def initialize(account:, user:, grant:, zone: Time.zone)
    @scope = { account: account, user: user, grant: grant, zone: zone }
    @zone = zone
  end

  # Quién puede ver la conversación lo decide AiAgent, que va primero.
  def call(conversation_id:, message_id: nil, about: nil, guesses: true)
    base = Support::Checks::AiAgent.new(**@scope).call(conversation_id: conversation_id)
    conversation = @scope[:account].conversations.find_by!(display_id: conversation_id)
    message_id ||= Support::TurnReview::TesterMark.open_message(conversation)
    read(conversation, message_id, about)
    return tester_report(base) if @mark.tester? && !@scope[:grant].writable?('ai_agents')

    found = with_diagnosis(turn_findings(base.findings))
    @verdict = decide(base.findings, found)
    Support::Report.new(check: 'ai_agent', target: base.target, findings: about_turn(base.findings, message_id) + @mark.facts + shown(found, guesses))
  end

  private

  def read(conversation, message_id, about)
    @turn = Support::TurnReview::Turn.new(conversation, message_id: message_id, about: about)
    @mark = Support::TurnReview::TesterMark.new(@turn, zone: @zone)
    @turn.add_about(@mark.note)
  end

  # Quien solo prueba ve lo suyo, sin la causa.
  def tester_report(base) = Support::Report.new(check: 'ai_agent', target: base.target, findings: @mark.facts + [@mark.for_reviewer])

  # Lo que cree el entrenador, solo si aquí no se comprobó nada (T-D24).
  def with_diagnosis(found) = found.any? { |item| item.status == 'fail' } ? found : found + @mark.diagnosis

  def shown(found, guesses) = guesses ? found + [open_end].compact : found.select { |item| item.status == 'fail' }

  def turn_findings(base)
    return [] unless reviewable? && not_its_turn(base).nil?

    steps.each_with_object([]) do |step, found|
      found.concat(run(step))
      break found if found.any? { |item| item.status == 'fail' }
    end
  end

  def steps
    setup = @turn.engine == '2' ? Support::TurnReview::SetupTwo : Support::TurnReview::SetupOne
    [Support::TurnReview::Errors.new(@turn), Support::TurnReview::LiteralFile.new(@turn), setup.new(@turn),
     Support::TurnReview::Abilities.for(@turn), Support::TurnReview::SourceState.new(@turn), Support::TurnReview::Reading.new(@turn),
     Support::TurnReview::LaterChange.new(@turn, texts: @scope[:grant].allowed?('ai_agents'), zone: @zone)]
  end

  # Un paso que truena no tumba a los demás, pero ya no se puede decir «no encontré nada».
  def run(step)
    step.call
  rescue StandardError => e
    Support::InternalErrors.record(e, source: 'agent_1', level: 'warning', place: step.class.name)
    Rails.logger.error("[Support::Checks::AgentTurn] #{step.class} conversación #{@turn.conversation.id}: #{e.class} #{e.message}")
    [Support::TurnReview.finding('none.step_unavailable', 'unknown', 'Una parte de la revisión del agente no se pudo hacer')]
  end

  def reviewable? = @turn.incoming.present? && @turn.template.present? && !waiting?

  def waiting? = @turn.reply.nil? && @turn.incoming.created_at > Support::Checks::AiAgent::REPLY_GRACE.ago

  # Paso 1. Si contestó, le tocaba: lo que hoy la calle no explica esa respuesta.
  def not_its_turn(base)
    return if @turn.reply

    base.find { |item| item.status == 'fail' } || base.find { |item| Support::TurnReview::EXPECTED.include?(item.code) }
  end

  def decide(base, found)
    return if @turn.incoming.nil? || waiting?

    cause = [not_its_turn(base), *found.select { |item| item.status == 'fail' }].compact.first
    code = [cause, *found.select { |item| item.status == 'warn' }].compact.first&.code
    { kind: Support::TurnReview.kind_of(code), code: code, proven: cause.present? }
  end

  # Se dice que no se encontró: el modelo no debe inventar una causa.
  def open_end
    return if @verdict.nil? || @verdict[:code] || @turn.template.nil? || @mark.closed?
    return @mark.unrated if @mark.unrated?

    title = @turn.reply ? 'No encontré por qué contestó así' : 'Le tocaba contestar y no encontré por qué no lo hizo'
    Support::TurnReview.finding('none.unproven', 'unknown', title,
                                detail: 'Lo que se puede revisar aquí está bien.', action: 'Levanta un caso a soporte para revisarlo a fondo.')
  end

  # Con un mensaje señalado, lo que hizo en ese y no en el último.
  def about_turn(base, message_id)
    return base if message_id.blank? || @turn.reply.nil?

    base.reject { |item| LAST_MESSAGE.include?(item.code) } + [replied]
  end

  def replied
    lines = AgentTester::Trace.lines(@turn.trace, account: @turn.account).first(Support::Checks::AiAgent::TRACE_LINES)
    at = @turn.reply.created_at.in_time_zone(@zone).strftime('%d/%m a las %H:%M')
    Support::Finding.new(code: 'ai_agent.conversation.replied', status: 'ok', title: "La IA contestó ese mensaje el #{at}",
                         detail: lines.join(' · ').presence)
  end
end
