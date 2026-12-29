# frozen_string_literal: true

# Motor 2.0 — las fallas de un turno, para soporte (docs/soporte_configuracion_o_codigo_plan.md G0): de qué conversación y
# agente son, y cuando el modelo no contestó. Lo incluye Motor2::Runner.
module Motor2::TurnErrors
  private

  def with_error_context(&)
    ids = { account_id: @account.id, conversation_id: @conversation&.id, tracking_template_id: @config.template&.id }
    Support::ErrorContext.with(**ids, &)
  end

  # Se guarda el código HTTP, no el cuerpo.
  def no_answer
    Support::InternalErrors.note(@error.to_s[/\AOpenAI HTTP \d+/] || 'El modelo no respondió', source: 'agent_2')
    Motor2::Runner::Result.new(error: ['El modelo no respondió.', @error].compact.join(' — '), trace: @trace.to_h)
  end
end
