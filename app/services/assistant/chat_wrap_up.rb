# frozen_string_literal: true

# Asistente (Dali) — cuando el turno no termina en una respuesta (2026-12-15). Antes salía «revisa que la integración de
# OpenAI esté activa» aunque OpenAI sí contestara: se habían acabado las vueltas de funciones o la IA contestó vacío.
#   - entonces se le pide UNA última respuesta sin funciones (lo que alcanzó a hacer o el dato que le falta);
#   - si tampoco, «No alcancé a terminar…» (assistant.no_answer), y el aviso de OpenAI solo cuando OpenAI falló;
#   - cada caso queda en el log: «[Assistant] sin respuesta (se acabaron las vueltas|vacía) · funciones: …».
module Assistant::ChatWrapUp
  WRAP_UP = 'Ya no puedes usar funciones en este turno. Contesta AHORA al usuario con lo que ya sabes: lo que encontraste o ' \
            'propusiste (las propuestas esperan su «Confirmar») y, si te falta algo para terminar, pregúntale SOLO ese dato. ' \
            'NO puedes buscar ni hacer nada más: nunca escribas «un momento», «voy a buscar» ni «ahora reviso». Si quedó algo sin ' \
            'hacer, termina con «Si quieres, pídeme lo que faltó: …» diciendo qué. ' \
            'No digas que hubo un error ni menciones funciones.'

  private

  # Corre una función que pidió la IA y regresa su resultado para la plática (lo que trae también va al bloque).
  def use_tool(call)
    name = call.dig('function', 'name')
    (@used ||= []) << name
    outcome = @tools.call(name, parse_args(call.dig('function', 'arguments')))
    @analysis ||= outcome[:analysis]
    yield outcome
    { role: 'tool', tool_call_id: call['id'], content: outcome[:result].to_json }
  end

  # Se acabaron las vueltas o la IA no escribió nada: una última respuesta sin funciones. nil si tampoco (queda en el log).
  def wrap_up(messages, why)
    @stopped = why
    message = complete([*messages, { role: 'user', content: "(Aviso del sistema, no del usuario) #{WRAP_UP}" }], tool_choice: 'none')
    text = message&.dig('content').presence
    Rails.logger.warn("[Assistant] sin respuesta (#{why}) · funciones: #{@used.to_a.last(4).join(', ')}") unless text
    text
  end

  # Sin texto: con propuestas, que las revise; si OpenAI sí contestó pero no terminó, que lo diga así (no es OpenAI).
  def fallback(proposals)
    return I18n.t('assistant.review_proposal') if proposals.any?

    @stopped ? I18n.t('assistant.no_answer') : ai_unavailable_text('assistant.unavailable')
  end
end
