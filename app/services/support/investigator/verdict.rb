# Investigador de soporte · G2 (docs/soporte_configuracion_o_codigo_plan.md §3): de qué es la falla. El modelo propone y esto lo comprueba:
# si no hay prueba, queda «sin_confirmar», diga lo que diga.
#   «codigo» en un agente IA   el turno se quedó callado con un error guardado en una línea nuestra, y lo cita; o su configuración está sana,
#                              sabe hacerlo, y cita la línea del código que lo explica
#   «codigo» en lo demás       cita un error guardado nuestro, o un renglón de los datos y la línea del código
#   cualquier otro             cita algo que sí leyó, y no hay una falla nuestra comprobada en ese turno
class Support::Investigator::Verdict
  UNPROVEN = 'sin_confirmar'.freeze
  KINDS = ['configuracion', 'conocimiento', 'limite', 'codigo', 'proveedor', 'esperado', UNPROVEN].freeze

  # proofs: la evidencia que sí se leyó (Support::Investigator::Note). agent_case: Dali ya lo trató como un problema de su agente.
  def initialize(stated, toolbox:, proofs:, agent_case: false)
    @stated = stated.presence_in(KINDS) || UNPROVEN
    @toolbox = toolbox
    @proofs = proofs
    @agent_case = agent_case
  end

  def kind = refused ? UNPROVEN : @stated

  # Por qué no se aceptó lo que propuso el modelo (support.investigator.note.refused.*), o nil.
  def refused
    case @stated
    when UNPROVEN then nil
    when 'codigo' then 'no_code_proof' unless code_proven?
    else @proofs.empty? ? 'no_proof' : our_fault
    end
  end

  # El error que cita es de otra versión del sistema: pudo ya estar corregido.
  def old_version? = cited_errors.any? && SupportInternalError.where(id: cited_errors).where.not(app_version: GIT_HASH).exists?

  private

  def turns = @toolbox.agents.turns

  # Un servicio externo pudo caerse y además tronar lo nuestro.
  def our_fault = ('our_fault' if @stated != 'proveedor' && turns.any? { |turn| turn.proven?('ours') })

  def agent_case? = @agent_case || @toolbox.agent_read?

  def code_proven?
    return turns.any? { |turn| turn_proves?(turn) } if turns.any? || agent_case?

    cited_errors.intersect?(@toolbox.agents.our_errors.to_a) || (cited_line? && @proofs.any? { |proof| proof['tabla'].present? })
  end

  def turn_proves?(turn)
    return cited_errors.intersect?(turn.error_ids & @toolbox.agents.our_errors.to_a) if turn.proven?('ours')

    turn.healthy? && cited_line?
  end

  def cited_errors
    @cited_errors ||= @proofs.select { |proof| proof['tabla'] == Support::Investigator::AgentTools::ERRORS }.pluck('id').compact
  end

  def cited_line? = @proofs.any? { |proof| @toolbox.lines_read.include?([proof['archivo'], proof['linea']]) }
end
