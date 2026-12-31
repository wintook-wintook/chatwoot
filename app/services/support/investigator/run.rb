# Investigador de soporte · F7: investiga un caso de principio a fin y deja la nota.
#   Support::Investigator::Run.new(investigation).call → la nota del caso (CaseEvent); si salió de una plática, la investigación con su result
# Al acabarse los pasos o el gasto no se corta: se le pide concluir con lo que ya leyó.
class Support::Investigator::Run
  ROUNDS = 30
  RESERVE = 0.10 # USD que se guardan para la conclusión

  attr_reader :result, :toolbox

  def initialize(investigation, model: Support::Investigator::Model.new)
    @investigation = investigation
    @model = model
    @toolbox = Support::Investigator::Toolbox.new(investigation)
    @brief = Support::Investigator::Brief.new(investigation)
  end

  def call
    note = conclude(investigate)
    note = conclude(look_elsewhere) if note.refused == 'not_located' && !spent?
    return keep(note) if @investigation.from_chat?

    @investigation.finish!(confidence: note.confidence, verdict: note.verdict)
    Support::Escalation.in_portal_locale do
      @investigation.case_ticket.add_internal_note!(content: note.to_s).tap { report_fault(note) }
    end
  end

  private

  def conclude(result)
    @result = result
    place = Support::Investigator::Place.new(@investigation) if @investigation.from_chat?
    Support::Investigator::Note.new(result, @toolbox, agent_case: @brief.agent_case?, place: place)
  end

  # Señaló una bandeja sin ver ahí el problema: una vez, que lo busque en todas.
  def look_elsewhere
    @input << { role: 'user', content: Support::Investigator::Brief::LOST }
    talk
  end

  # Sin caso no hay dónde poner la nota: se guarda. Quién contesta y con qué lo decide Support::Investigator::Reply; aquí no se le dice nada a nadie.
  def keep(note)
    text = Support::Escalation.in_portal_locale { note.to_s }
    kept = @result.slice('causa', 'que_hacer', 'descartado', 'para_el_cliente')
    kept = kept.merge('nota' => text, 'linea' => note.code_line, 'error' => note.error&.id, 'en_vivo' => note.live?,
                      'version_anterior' => note.old_version?, 'hallazgos' => note.confirmed_codes, 'encontrado' => note.confirmed_texts)
    # Pudo haber pasado ya a una persona por tardar (Support::Investigator::Delivery): eso no se pierde.
    @investigation.with_lock do
      @investigation.finish!(confidence: note.confidence, verdict: note.verdict, result: @investigation.result.to_h.merge(kept.compact))
    end
    @investigation
  end

  # Lo comprobado del código llega solo a desarrollo, la haya pedido una persona o no (docs/dali_fallas_conocidas_plan.md D6). Si no se puede,
  # la nota ya quedó.
  def report_fault(note)
    return unless note.verdict == 'codigo' && note.code_line

    Support::CodeFault.new(@investigation, line: note.code_line, cause: @result['causa'], error: note.error).report!
  rescue StandardError => e
    Support::InternalErrors.record(e, source: 'job', level: 'warning', place: self.class.name)
    Rails.logger.error("[investigador] caso de la falla, investigación #{@investigation.id}: #{e.class}")
  end

  def investigate
    @input = [{ role: 'user', content: @brief.case_text }]
    talk
  end

  def talk
    ROUNDS.times do
      reply = ask(last: spent?)
      return JSON.parse(reply.text) if reply.calls.empty?

      reply.calls.each { |call| @input << { type: 'function_call_output', call_id: call['call_id'], output: use(call) } }
    end
    JSON.parse(ask(last: true).text)
  end

  def ask(last:)
    reply = @model.call(instructions: @brief.instructions, input: @input, tools: @toolbox.definitions,
                        schema: Support::Investigator::Brief::SCHEMA, last: last)
    @investigation.add_cost!(reply.cost)
    @input.concat(reply.items)
    reply
  end

  def spent? = @exhausted || @investigation.cost_usd >= SupportInvestigation::COST_MAX - RESERVE

  def use(call)
    @toolbox.call(call['name'], JSON.parse(call['arguments'].presence || '{}'))
  rescue JSON::ParserError
    { error: 'argumentos inválidos' }.to_json
  rescue Support::Investigator::LimitReached => e
    @exhausted = true
    { error: "#{e.message} Concluye con lo que ya leíste." }.to_json
  end
end
