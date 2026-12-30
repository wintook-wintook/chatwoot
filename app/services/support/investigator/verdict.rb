# Investigador de soporte · G2 (docs/soporte_configuracion_o_codigo_plan.md §3): de qué es la falla. El modelo propone y esto lo comprueba:
# si no hay prueba, queda «sin_confirmar», diga lo que diga.
#   «codigo» en un agente IA   el turno se quedó callado con un error guardado en una línea nuestra, y lo cita; o su configuración está sana,
#                              sabe hacerlo, y cita la línea del código que lo explica
#                              (el archivo que no se adjuntó no deja error guardado: basta la línea)
#   «codigo» en lo demás       cita un error guardado nuestro, o un renglón de los datos y la línea del código
#   «ia»                       (G3) configuración y fuentes sanas, y al repetir falla unas sí y otras no; en el 1.0 también si las 3 salen bien,
#                              porque lo que no se ve es la redacción
#   cualquier otro             cita algo que sí leyó, y no hay una falla nuestra comprobada en ese turno
class Support::Investigator::Verdict
  UNPROVEN = 'sin_confirmar'.freeze
  KINDS = ['configuracion', 'conocimiento', 'limite', 'codigo', 'ia', 'proveedor', 'esperado', UNPROVEN].freeze

  # lost: señala una bandeja sin haber visto ahí el problema (Support::Investigator::Place).
  # proofs: la evidencia que sí se leyó (Support::Investigator::Note). agent_case: Dali ya lo trató como un problema de su agente.
  def initialize(stated, toolbox:, proofs:, agent_case: false, failures: nil, lost: false) # rubocop:disable Metrics/ParameterLists
    @stated = stated.presence_in(KINDS) || UNPROVEN
    @toolbox = toolbox
    @proofs = proofs
    @agent_case = agent_case
    @failures = failures
    @lost = lost
  end

  def kind = refused ? UNPROVEN : @stated

  # Por qué no se aceptó lo que propuso el modelo (support.investigator.note.refused.*), o nil.
  def refused = kind_refused || ('not_located' if @lost && @stated != UNPROVEN)
  # El error que cita es de otra versión del sistema: pudo ya estar corregido.
  def old_version? = cited_errors.any? && SupportInternalError.where(id: cited_errors).where.not(app_version: GIT_HASH).exists?

  # Lo que se repitió, para la nota: [cómo salió, datos], o nil. En el 2.0 cuántas fallaron lo dice la IA que leyó las respuestas.
  def repeated
    again = @toolbox.agents.repeats.values.last or return
    return ['incomplete', {}] unless again.complete?
    return ['route', { count: again.same_route }] if again.one?

    how_many
  end

  private

  def kind_refused
    case @stated
    when UNPROVEN then nil
    when 'codigo' then 'no_code_proof' unless code_proven?
    else unproven || ('no_repeat' if @stated == 'ia' && !ai_missed?)
    end
  end

  def how_many
    return if @failures.nil? || !@failures.between?(0, Support::Investigator::Repeat::TIMES)

    @failures.zero? ? ['answer_none', {}] : ['answer', { count: @failures }]
  end

  def turns = @toolbox.agents.turns

  # Un servicio externo pudo caerse y además tronar lo nuestro.
  def our_fault = ('our_fault' if @stated != 'proveedor' && turns.any? { |turn| turn.proven?('ours') })

  def unproven = @proofs.empty? ? 'no_proof' : our_fault

  def agent_case? = @agent_case || @toolbox.agent_read?

  def code_proven?
    return turns.any? { |turn| turn_proves?(turn) } if turns.any? || agent_case?

    cited_errors.intersect?(@toolbox.agents.our_errors.to_a) || (cited_line? && @proofs.any? { |proof| proof['tabla'].present? })
  end

  def turn_proves?(turn)
    return cited_line? if turn.verdict.to_h[:code] == 'agent_turn.ours.file_not_sent'
    return cited_errors.intersect?(turn.error_ids & @toolbox.agents.our_errors.to_a) if turn.proven?('ours')

    @toolbox.agents.healthy?(turn) && cited_line? && !repeat_of(turn)&.inconsistent?(@failures)
  end

  def repeat_of(turn) = @toolbox.agents.repeats[turn.message_id]

  def ai_missed?
    turns.any? do |turn|
      again = repeat_of(turn)
      again && @toolbox.agents.healthy?(turn) && (again.inconsistent?(@failures) || again.steady?)
    end
  end

  def cited_errors
    @cited_errors ||= @proofs.select { |proof| proof['tabla'] == Support::Investigator::AgentTools::ERRORS }.pluck('id').compact
  end

  def cited_line? = @proofs.any? { |proof| @toolbox.lines_read.include?([proof['archivo'], proof['linea']]) }
end
