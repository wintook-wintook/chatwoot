# Que Dali no invente datos de la cuenta (docs/dali_resultados_campanas_plan.md F2). Dos cosas: la regla del prompt y, si aun
# así contesta con nombres, listas o cifras sin haber consultado nada en ese mensaje, se le pide UNA vez que consulte.
# Se incluye en PortalCommunity::DaliAnswer.
module PortalCommunity::DaliGrounding
  # A «¿cuáles son?» (sus 7 usuarios) contestó 7 nombres y 6 no existían: de la plática solo tenía el total (28/12/2026).
  GROUNDED_RULE = <<~RULES.strip.freeze
    - Nombres, listas y cifras de su cuenta salen SOLO de lo que consultes en ESTE mensaje. La plática no trae lo que se
      consultó antes: si pide más de lo que ya se dijo («¿cuáles son?», «¿y los demás?»), vuelve a consultar. Nunca completes
      una lista por tu cuenta.
  RULES
  DATA_LIKE = /^\s*(?:\d+[.)]|[-*•])\s|\d/
  CHECK_FIRST = 'No consultaste nada para contestar esto. Si trae nombres, listas o cifras de su cuenta que no estén TAL CUAL en la ' \
                'plática, o pasos de uso que no salgan de una guía, consulta ahora con la herramienta que toque y contesta con eso. Si ' \
                'todo está ya en la plática, repite tu respuesta igual. No menciones esta revisión.'.freeze

  private

  def rounds(messages, tools, choices)
    self.class::MAX_ROUNDS.times do
      message = complete(messages)
      return nil unless message

      calls = message['tool_calls']
      if calls.blank?
        return message['content'] unless unchecked_data?(message['content'], messages)

        messages.push(message.slice('role', 'content'), { role: 'system', content: CHECK_FIRST })
        next
      end

      messages << message.slice('role', 'content', 'tool_calls')
      calls.each { |call| messages << use_tool(call, tools, choices) }
      return nil if @ask
    end
    nil
  end

  # Dio nombres, listas o cifras sin consultar nada en este turno: una vez, se le pide que consulte.
  def unchecked_data?(content, messages)
    return false if @rechecked || @member.nil? || !DATA_LIKE.match?(content.to_s)
    return false if messages.any? { |message| message[:role] == 'tool' }

    @rechecked = true
  end
end
