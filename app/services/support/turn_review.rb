# Soporte: configuración o código · G1 (docs/soporte_configuracion_o_codigo_plan.md §3): por qué un agente IA no hizo lo que
# debía en UN mensaje. Cada paso devuelve [Support::Finding] con código «agent_turn.<tipo>.<motivo>».
#   fail  causa comprobada · warn  sospecha: hay algo mal, pero no se sabe si fue eso
# El tipo es para soporte y para el investigador (G2). Al cliente nunca se le habla de «configuración o código» (D7): los
# textos solo dicen qué pasa y qué hacer. En `action` no van nombres del cliente: ese texto se comparte como solución.
module Support::TurnReview
  # expected  es lo esperado          setup   cómo está armado el agente    knowledge  lo que dicen sus fuentes
  # limit     no sabe hacerlo         provider  OpenAI, Google…             ours  falla nuestra      none  sin confirmar
  KINDS = %w[expected setup knowledge limit provider ours none].freeze
  # Los de Support::Checks::AiAgent que son lo esperado, no algo mal armado.
  EXPECTED = %w[campaign_paused opted_out seller_owns paused ended person_wrote].map { |key| "ai_agent.conversation.#{key}" }.freeze

  module_function

  def finding(key, status, title, **) = Support::Finding.new(code: "agent_turn.#{key}", status: status, title: title, **)

  def kind_of(code)
    return 'none' if code.nil?

    prefix, kind = code.to_s.split('.')
    return KINDS.include?(kind) ? kind : 'none' if prefix == 'agent_turn'
    return 'ours' if code == 'ai_agent.ai.platform'

    EXPECTED.include?(code) ? 'expected' : 'setup'
  end

  def agent_where(template) = template && format(Support::Checks::AiAgent::AGENT_WHERE, name: template.name)
end
