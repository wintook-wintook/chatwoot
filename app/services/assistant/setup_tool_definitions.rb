# frozen_string_literal: true

# Asistente (Dali) — el pase al Constructor (formato de OpenAI). Lo que hace vive en Assistant::SetupTools.
module Assistant::SetupToolDefinitions
  D = Assistant::ToolDefinitions

  STAGES = { type: 'array', items: { type: 'string' },
             description: 'Etapas del avance, en orden, con las palabras del negocio (2 a 6). Sin las de resultado ' \
                          '(Ganada, Perdida, Cerrado, Cancelada) ni «Pospuesta»/«En espera»: esas se agregan solas.' }.freeze
  REASONS = { type: 'array', items: { type: 'string' } }.freeze

  # 2026-12-07 — Dali, el asistente, ya no arma la cuenta: eso es de Dali · Constructor. propose_account_setup sigue en
  # Assistant::SetupTools (las tarjetas que ya estaban se pueden confirmar), pero ya no se le ofrece al modelo.
  ALL = [
    D.fn('open_builder', 'Abre el Constructor («Construye tu Kontrolya con Dali») con lo que el usuario pidió ARMAR, AGREGAR o ' \
                         'CAMBIAR en su cuenta (procesos, etapas, motivos, módulos, agentes, portal, tipos de unidad o equipo, ' \
                         'horario). Solo administradores.',
         { pedido: D.str('Lo que pidió, en sus palabras (el Constructor lo recibe ya escrito)') }, %w[pedido])
  ].freeze
end
