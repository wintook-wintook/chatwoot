# frozen_string_literal: true

# «Atención a prospectos» › Precios y cotización (2026-12-08): dar un precio ES empezar una cotización. Una sola elección
# (answers['price_flow']) decide si da precios, si va armando su cotización en el chat y quién se la manda; antes eran
# «¿Da el precio?» (Cómo ofrece), Cotizaciones e «Ir armando la cuenta» por separado y se podían contradecir.
#
#   quote    da el precio y le ofrece «¿Te lo agrego a tu cotización?»; la va armando y, al pedirla, sale
#   asked    igual, pero el precio solo si lo pregunta
#   advisor  no da precios: junta lo que quiere y arma la cotización en borrador para que el asesor la revise
#   none     no da precios ni cotiza: anota lo que quiere y lo pasa al asesor
#
# Cuándo la manda (answers['quote']['mode']): draft (la revisa el vendedor, recomendado) o send (directo). Armar la
# cotización solo se puede con los precios del Catálogo; con una hoja, predefinidas o el Inventario da el precio de su
# fuente y la cotización formal la hace el asesor. Sin price_flow (agentes de antes, sin volver a guardar) todo queda
# como estaba (price_mode, quote.mode y quote.cart por separado).
module Motor2::Functions::ProspectPriceFlow
  PRICE_FLOWS = %w[quote asked advisor none].freeze
  PRICE_BY_FLOW = { 'quote' => 'always', 'asked' => 'asked', 'advisor' => 'advisor', 'none' => 'advisor' }.freeze

  # Con «No contesta dudas» (Cómo platica) no da precios ni cotiza: su trabajo es solo preguntar y calificar (2026-12-08:
  # si no, prometía «el precio lo reviso y te confirmo» y tenía a la mano la cotización).
  def price_flow
    return 'none' unless answers_doubts?

    flow = answer(:price_flow).to_s.presence_in(PRICE_FLOWS)
    flow = 'none' if flow && price_source == 'none'
    flow
  end

  # ¿Se puede armar la cotización? Con los precios del Catálogo y productos en él.
  def builds_quotes? = price_source == 'catalog' && config.account.catalog_items.exists?

  def quote_mode
    flow = price_flow
    return super unless flow
    return 'off' if flow == 'none' || !builds_quotes?
    return 'draft' if flow == 'advisor'

    super == 'send' ? 'send' : 'draft'
  end

  def quote_cart?
    return super unless price_flow

    %w[quote asked].include?(price_flow) && quote_mode != 'off'
  end

  # Lo de «¿Da el precio?» de antes (Recomendar, Unidades y la línea de precios del prompt).
  def effective_price_mode
    price_flow ? PRICE_BY_FLOW[price_flow] : answer(:price_mode).presence_in(Motor2::Functions::ProspectUnits::PRICE_MODES)
  end

  # Si la pide antes de terminar las preguntas: primero las preguntas (recomendado) o en cuanto la pide. Sin elegir
  # (agentes de antes), en cuanto la pide.
  def quote_after_questions? = price_flow.present? && answer(:quote).to_h['after_questions'] != false

  # En el chat se dice «tu cotización» (Motor2::Skills::QuoteCart; los demás agentes siguen con «tu cuenta»).
  def cart_word = price_flow ? 'cotización' : 'cuenta'

  # Da el precio pero la cotización formal la hace el asesor (precios fuera del Catálogo).
  def quote_flow_line
    return nil unless %w[quote asked].include?(price_flow) && quote_mode == 'off'

    '- Cotización formal: no la armas tú. Si la pide, anota qué productos y cuántos y pásalo con pasar_a_humano: su asesor ' \
      'se la manda.'
  end
end
