# frozen_string_literal: true

# Asistente (Dali) — liga de prueba de un agente (formato de OpenAI). Lo que hace vive en Assistant::AgentDemoTools y
# Assistant::AgentDemoRunner.
module Assistant::AgentDemoToolDefinitions
  D = Assistant::ToolDefinitions

  ALL = [
    D.fn('propose_agent_demo_link',
         'Propone crear una liga pública para que un prospecto pruebe un agente de IA (Motor 2.0) platicando con él desde su ' \
         'celular, sin WhatsApp ni Telegram. Las citas se simulan y la plática queda en Conversaciones, bandeja «Pruebas de ' \
         'agentes». Solo administradores. Requiere confirmación. Si no dice los días, pregunta cuántos días de vigencia.',
         { agent_id: D.int('Id del agente (de list_agents)'), agent_name: D.str('Nombre del agente si no tienes el id'),
           days: D.int('Días de vigencia (1 a 365)'), name: D.str('Para quién es la liga (opcional)') }, %w[days])
  ].freeze
end
