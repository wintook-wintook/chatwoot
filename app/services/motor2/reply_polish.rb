# frozen_string_literal: true

# Motor 2.0 — los últimos retoques del mensaje (2026-12-08, análisis de «Atención a prospectos»): la pregunta de la
# lista en minúscula después de coma y sin repetir el «Gracias por compartirlo» del mensaje anterior. Lo incluye
# Motor2::QuestionGuard (guard_turn los corre al final).
module Motor2::ReplyPolish
  include Motor2::ProspectPolish

  CART_TOOLS = %w[agregar_a_cuenta quitar_de_cuenta ver_cuenta cotizar].freeze

  # La pregunta de la empresa que toca en este mensaje, o nil (Motor2::Skills::OfferList).
  def open_question = pending_question

  private

  # Precios y cotización (2026-12-08, Motor2::Functions::ProspectPriceFlow), lo que el modelo no siempre respeta:
  #   - «No da precios»: un monto que salió de sus fuentes (p. ej. una predefinida) no se le dice;
  #   - da el precio y arma su cotización: si dio un precio y no le ofreció agregarlo, esa es la pregunta del mensaje
  #     (la de calificar va en el siguiente).
  def price_rules(text)
    function = @config&.function
    return text unless function.respond_to?(:effective_price_mode) && function.price_flow
    return without_prices(text) if function.effective_price_mode == 'advisor'

    offer_cart(text, function)
  end

  def without_prices(text)
    kept = text.split(/(?<=[.!?])\s+/)
    clean = kept.grep_v(Motor2::Runner::MONEY)
    return text if clean.size == kept.size

    note = 'Un asesor te da el precio.'
    question = clean.pop if clean.last.to_s.include?('?')
    [*clean, note, question].compact.join(' ')
  end

  def offer_cart(text, function)
    return text unless function.quote_cart? && text.match?(Motor2::Runner::MONEY) && !text.match?(Motor2::Skills::QuoteCart::OFFERED)
    return text if @state.to_h['cart_declined'] || @trace.tools.any? { |t| CART_TOOLS.include?(t['name']) }

    offer = "¿Te lo agrego a tu #{function.cart_word}?"
    body = text.sub(/\s*¿[^¿?]*\?\s*\z/, '').strip
    "#{body} #{offer}"
  end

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
