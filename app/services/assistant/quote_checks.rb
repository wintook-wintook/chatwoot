# frozen_string_literal: true

# Asistente (Dali) — revisiones de lo que propone el modelo al cotizar (Assistant::QuoteTools):
#   catalog_choice? varias opciones del Catálogo encajan igual → `note` para que pregunte cuál
#   item_catalog    la partida del Catálogo aunque el modelo no mande su id
#   card_totals     los totales de la tarjeta iguales a los de la cotización creada
module Assistant::QuoteChecks
  CATALOG_CHOOSE = 'Varias opciones encajan igual con lo que pidió: pregúntale cuál (o cuántas de cada una) antes de ' \
                   'cotizar; no repartas la cantidad ni escojas tú.'
  SAID_LATELY = 8

  # Lo que escribió el usuario en los últimos mensajes (con el de ahora).
  def self.said(thread)
    thread.messages.last(SAID_LATELY).select { |m| m['role'] == 'user' }.pluck('content').join(' ')
  end

  private

  # `price` sin impuesto (lo que se cotiza) y, si el catálogo ya lo incluye, también `price_with_tax`.
  def catalog_ref(item)
    return distributor_ref(item) if @grant.respond_to?(:distributor?) && @grant.distributor?

    ref = { id: item.id, name: item.name, sku: item.sku, kind: item.kind, unit: item.unit, price: item.quote_unit_price.to_f }
    item.price_includes_tax? ? ref.merge(price_with_tax: item.price.to_f) : ref
  end

  # Distribuidor (2026-12-04): la partida con SU precio desde que se propone (la tarjeta no enseña el general); lo que
  # no es del catálogo se rechaza aquí y no hasta confirmar. A los demás, tal cual.
  def role_item(item)
    return item unless @grant.respond_to?(:distributor?) && @grant.distributor?

    item['catalog_item_id'] ||= item_catalog(item)&.id
    Distributors.item_attrs(@account, Distributors.price_list_id(@grant.account_user), item).stringify_keys
                .merge('_from_list' => true) # su precio de lista; Assistant::QuoteCurrency lo convierte
  end

  # Distribuidor: su precio (el de su lista; si el producto no está en ella, el de venta del catálogo).
  def distributor_ref(item)
    base = Distributors.list_price(item, Distributors.price_list_id(@grant.account_user))
    { id: item.id, name: item.name, sku: item.sku, kind: item.kind, unit: item.unit, price: item.quote_unit_price(base).to_f }
  end

  def catalog_choice?(scored)
    best = scored.first&.last
    scored.count { |(_, hits)| hits == best } > 1
  end

  # Por su id o, si el modelo no lo mandó, por el nombre exacto de un producto activo (si no, se volvía partida libre).
  def item_catalog(item)
    found = @account.catalog_items.find_by(id: item['catalog_item_id']) if item['catalog_item_id'].to_i.positive?
    return found if found || item['description'].blank?

    @account.catalog_items.where(active: true).find_by('LOWER(name) = ?', item['description'].to_s.strip.downcase)
  end

  # Los de Quotes::Withholdings, con el impuesto exacto de los precios del Catálogo que ya lo incluyen (QuoteItem#tax_amount):
  # la tarjeta dice lo mismo que la cotización creada (2 × $350 = $700, no $699.99).
  def card_totals(items, withhold)
    totals = Quotes::Withholdings.totals(items, withhold: withhold)
    fix = items.sum do |item|
      line = QuoteItem.new(item.slice('catalog_item_id', 'quantity', 'unit_price', 'discount_percent', 'tax_percent'))
      line.included_gross ? line.tax_amount - (line.net_amount * line.tax_percent / 100).round(2) : 0
    end
    totals.merge('tax' => (totals['tax'] + fix).to_f.round(2), 'total' => (totals['total'] + fix).to_f.round(2))
  end
end
