# frozen_string_literal: true

# Motor 2.0 — los últimos retoques del mensaje (2026-12-08, análisis de «Atención a prospectos»): la pregunta de la
# lista en minúscula después de coma y sin repetir el «Gracias por compartirlo» del mensaje anterior. Lo incluye
# Motor2::QuestionGuard (guard_turn los corre al final).
module Motor2::ReplyPolish
  private

  # La pregunta de la lista va «tal cual» (con mayúscula): después de coma o dos puntos va en minúscula
  # («Hola, Sofía, ¿qué tipo de negocio tienes?»). Solo la primera letra; los nombres propios en medio no se tocan.
  def lower_after_comma(text)
    text.to_s.gsub(/([,:]\s*)¿(\p{Lu})(?=\p{Ll})/) { "#{Regexp.last_match(1)}¿#{Regexp.last_match(2).downcase}" }
  end

  def thanked_before?(messages)
    previous = Array(messages).reverse.find { |m| m[:role].to_s == 'assistant' && m[:content].is_a?(String) }
    previous.present? && previous[:content].match?(THANKS)
  end

  THANKS = /\A\s*(¡?(perfecto|excelente|genial|muy bien|entendido|ok)[,!.]?\s*)?¡?(muchas\s+)?gracias\b[^.!?¿]{0,40}[.!]\s*/i

  # 2026-12-08: «Gracias por compartirlo.» al inicio de cada mensaje suena a encuesta: si el mensaje anterior del
  # agente ya empezaba agradeciendo, este va directo.
  def without_repeated_thanks(messages, text)
    return text unless thanked_before?(messages) && text.match?(THANKS)
    return text if text[THANKS].sub(/\A\s*¡?\p{Lu}/, '').match?(/\p{Lu}/) # «Gracias, Roberto.»: con su nombre se queda

    rest = text.sub(THANKS, '')
    rest.present? ? rest.sub(/\A¡?\p{Ll}/, &:upcase) : text
  end
end
