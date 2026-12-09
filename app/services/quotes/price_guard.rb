# frozen_string_literal: true

# Precio variable (2026-12-08) — en la cotización, quién puede cambiar el precio de una partida del catálogo:
#   - quien tiene «Cambiar precios» en su rol (Administrador; Supervisor de inicio): cualquiera;
#   - los demás (vendedor, distribuidor…): solo los productos con «Precio variable».
# El precio fijo es el de la lista de la cotización (o el del catálogo), sin impuesto si el catálogo lo incluye: el mismo
# que pone la pantalla. Una partida libre (sin producto) siempre se puede. Lo usan la cotización (QuotesController),
# el distribuidor (Distributors) y Dali (Assistant::QuoteTools).
module Quotes::PriceGuard
  module_function

  # «Por catalogar» (una captura libre que se mandó al catálogo) sigue como partida libre: su precio se puede cambiar.
  def can_change?(grant, item) = item.nil? || item.variable_price? || item.uncatalogued? || grant.can?(:change_prices)

  # El precio fijo de la partida; con quote, ya convertido a su moneda con su tipo de cambio (Quotes::Exchange).
  def fixed_price(item, price_list_id, quote: nil)
    base = item.quote_unit_price(item.price_in(price_list_id)).to_d
    return base.round(2) unless quote

    rates = Quotes::Exchange.rates_for(quote)
    (Quotes::Exchange.convert(item.account, base, source_currency(item, price_list_id), quote.currency, rates) || base).round(2)
  end

  # La moneda del precio: la de su renglón en la lista o, si no está en ella, la del producto.
  def source_currency(item, price_list_id)
    row = price_list_id.present? && item.list_prices.detect { |p| p.price_list_id == price_list_id.to_i }
    (row && row.currency.presence) || item.currency
  end

  # Error si la partida trae otro precio y no se puede. kept: los precios que la partida ya tenía en esta cotización
  # (una cotización vieja se puede volver a guardar tal cual); quote: para su moneda y tipo de cambio.
  def check!(grant, item, price_list_id, unit_price, context = {})
    return if unit_price.blank? || can_change?(grant, item)

    price = unit_price.to_d.round(2)
    return if price == fixed_price(item, price_list_id, quote: context[:quote]) || Array(context[:kept]).include?(price)

    raise ArgumentError, message(item)
  end

  # Dali: el precio que pidió para un producto, o nil para usar el del catálogo (el de lista con IVA cuenta como el del
  # catálogo: si no, el IVA se sumaba dos veces). Error si es otro y no puede cambiarlo.
  def requested(grant, item, price, quote: nil)
    return price unless item && price
    return nil if price.to_d == item.price.to_d

    check!(grant, item, grant_list_id(grant), price, { quote: quote })
    price
  end

  # El distribuidor cotiza con su lista: su precio es el «fijo» (Distributors).
  def grant_list_id(grant)
    grant.respond_to?(:distributor?) && grant.distributor? ? Distributors.price_list_id(grant.account_user) : nil
  end

  def message(item) = "«#{item.name}» tiene precio fijo: solo quien tiene «Cambiar precios» puede cambiarle el precio."
end
