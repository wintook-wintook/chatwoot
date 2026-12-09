# frozen_string_literal: true

# Las partidas que manda la pantalla de cotización (QuotesController#replace_items), ya limpias:
#   - distribuidor: solo del catálogo y al precio de su lista, salvo lo que puede cambiar (Distributors);
#   - partida libre con «Dar de alta en el catálogo»: queda ligada a un producto por catalogar (migración CRM Zeus);
#   - precio fijo: Quotes::PriceGuard. Los precios que la partida ya tenía en esta cotización se respetan.
class Quotes::ItemAttrs
  def initialize(quote, grant:, user:)
    @quote = quote
    @account = quote.account
    @grant = grant
    @user = user
    @kept = quote.items.where.not(catalog_item_id: nil).group_by(&:catalog_item_id)
                 .transform_values { |items| items.map { |i| i.unit_price.to_d.round(2) } }
  end

  # attrs: la partida permitida (hash); add_to_catalog: la casilla de la partida libre.
  def call(attrs, add_to_catalog: false)
    return Distributors.item_attrs(@account, @quote.price_list_id, attrs, grant: @grant, quote: @quote) if @grant.distributor?

    attrs[:catalog_item_id] = @account.catalog_items.where(id: attrs[:catalog_item_id]).pick(:id)
    attrs[:catalog_item_id] ||= Quotes::CatalogExtras.uncatalogued_item(@account, attrs, @user)&.id if add_to_catalog
    check_price(attrs)
    attrs
  end

  private

  def check_price(attrs)
    item = attrs[:catalog_item_id] && @account.catalog_items.find_by(id: attrs[:catalog_item_id])
    return unless item

    Quotes::PriceGuard.check!(@grant, item, @quote.price_list_id, attrs[:unit_price], { kept: @kept[item.id], quote: @quote })
  end
end
