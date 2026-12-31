# frozen_string_literal: true

# Terminar — el objetivo se cumplió, o no es para nosotros. Siempre prendida.
class Motor2::Skills::Finish < Motor2::Skills::Base
  def self.key = 'finish'

  # 2026-12-10: con mensaje final de la empresa (Motor2::Functions::ProspectClosing) el agente no se despide.
  CLOSING_NOTE = 'Listo. NO te despidas ni digas qué sigue: el sistema le manda al cliente el mensaje final de la empresa. ' \
                 "Si en su último mensaje preguntó algo, contéstalo en una o dos frases; si no, escribe solo #{Motor2::Runner::NO_MESSAGE}.".freeze

  def self.closing?(config, kind)
    function = config.function
    function.respond_to?(:closing?) && function.closing?(kind)
  end

  # «Atención a clientes» (Áreas) no termina ni descarta: atiende, levanta casos o pasa al equipo. El
  # «Vendedor de campaña» tiene los suyos (le_interesa, no_le_interesa, confirmar, encuesta).
  def on? = !config.skill_on?(:areas) && !config.skill_on?(:campaign)

  # Con «Calificar» prendida, el objetivo se cumple con prospecto_calificado (no hay objetivo_cumplido).
  # Ya lo tiene un asesor (Motor2::Skills::QualifyPass): descartarlo le cerraría la conversación.
  def tools
    return [] if state['passed']

    tools = ending_tools
    # Con despedida propia de la empresa no se descarta: la conversación queda abierta (Motor2::Functions::ProspectInform).
    config.function.try(:discards?) == false ? tools.reject { |t| name_of(t) == 'descartar' } : tools
  end

  def ending_tools
    done = fn('objetivo_cumplido', 'Ya se logró el objetivo del agente. Después escribe solo el mensaje final.',
              { resumen: STR }, %w[resumen])
    discard = fn('descartar', 'No le interesa o no es para nosotros. Después escribe solo la despedida.',
                 { motivo: STR }, %w[motivo])
    return [discard] if config.skill_on?(:qualify) || config.function.try(:informs?) # el que solo informa no «cumple» y termina

    [done, discard]
  end

  def call(name, args)
    name == 'objetivo_cumplido' ? @turn.decide('done', args['resumen']) : @turn.decide('discarded', args['motivo'])
    return { ok: true, nota: CLOSING_NOTE } if name == 'descartar' && self.class.closing?(config, 'discarded')

    { ok: true, nota: 'Listo. Ahora escribe solo el mensaje final para el cliente (o [SIN_MENSAJE]).' }
  end
end
