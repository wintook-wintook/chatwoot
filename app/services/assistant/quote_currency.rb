# frozen_string_literal: true

# Asistente (Dali) — tipo de cambio al cotizar (2026-12-08; como la pantalla: Quotes::Exchange). La partida del
# catálogo con precio en otra moneda que la de la cotización entra convertida con el tipo de cambio del catálogo de
# Monedas, y guarda su precio de origen (source_currency / source_unit_price). Un precio que dio el usuario se toma ya
# en la moneda de la cotización. Sin tipo de cambio, Dali le dice que lo capturen. Se incluye en Assistant::QuoteTools.
module Assistant::QuoteCurrency
  private

  # Sin impuesto si el catálogo ya lo incluye. Si el modelo manda el precio de lista (con IVA) se toma como el del
  # catálogo: si no, el IVA se sumaba dos veces ($550 → $638).
  # Precio fijo (Quotes::PriceGuard): si no puede cambiarlo, Dali se lo dice al usuario.
  def item_price(item, catalog, description, draft = nil)
    return item['unit_price'].to_f if item['_from_list'] # distribuidor: el de su lista (se convierte después)

    price = Quotes::PriceGuard.requested(@grant, catalog, item['unit_price'].presence, quote: draft)
    price ||= catalog&.quote_unit_price
    raise ArgumentError, "Falta el precio de «#{description}»: pregúntaselo al usuario." if price.nil?

    price.to_f
  end

  # La cotización que se va a crear (sin guardar): su moneda, para convertir y para el precio fijo.
  def quote_draft(currency)
    Quote.new(account: @account, currency: (currency.presence || quote_settings.default_currency).to_s.upcase)
  end

  def in_currency(row, raw, draft)
    return row if row['catalog_item_id'].blank?
    # Ya convertida (la tarjeta confirmada); la del distribuidor se vuelve a convertir desde su lista.
    return row.merge(raw.slice('source_currency', 'source_unit_price')) if raw['source_currency'].present? && !raw['_from_list']

    catalog = @account.catalog_items.find(row['catalog_item_id'])
    return row unless catalog_priced?(raw, catalog)

    convert_row(row, catalog, draft)
  end

  def convert_row(row, catalog, draft)
    from = Quotes::PriceGuard.source_currency(catalog, dali_list_id)
    source = row['unit_price']
    rates = Quotes::Exchange.catalog_rates(@account)
    price = Quotes::Exchange.convert(@account, source, from, draft.currency, rates)
    raise ArgumentError, missing_rate(from, draft.currency, rates) if price.nil?

    row.merge('unit_price' => price.to_f, 'source_currency' => from, 'source_unit_price' => source)
  end

  def missing_rate(from, to, rates)
    local = Quotes::Exchange.local_code(@account)
    code = [to, from].find { |c| c != local && rates[c].nil? } || to
    "Falta el tipo de cambio de #{code} para cotizar «#{from}» en #{to}: pide que lo capturen en Catálogo › Monedas."
  end

  # El precio salió del catálogo (o de la lista del distribuidor), no lo dio el usuario.
  def catalog_priced?(raw, catalog)
    raw['_from_list'] || raw['unit_price'].blank? || raw['unit_price'].to_d == catalog.price.to_d
  end

  def dali_list_id
    @grant.respond_to?(:distributor?) && @grant.distributor? ? Distributors.price_list_id(@grant.account_user) : nil
  end
end
