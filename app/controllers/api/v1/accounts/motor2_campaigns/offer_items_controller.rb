# frozen_string_literal: true

# Campaña con IA · Ofrecer — «No está en el Catálogo» (un producto de un flyer): se graba en el Catálogo como «No
# catalogado» (Quotes::CatalogExtras, igual que en la cotización), así la IA lo dice con su precio de promoción y lo
# puede cotizar, sin que salga entre los productos del Catálogo. Si ya hay uno con ese nombre, se usa ese.
#
#   POST motor2_campaigns/offer_item { name, price, description, kind } → { catalog_item: { id, name, price, … } }
class Api::V1::Accounts::Motor2Campaigns::OfferItemsController < Api::V1::Accounts::BaseController
  def create
    name = params[:name].to_s.squish
    return render(json: { error: 'Escribe qué ofreces.' }, status: :unprocessable_entity) if name.blank?

    item = Quotes::CatalogExtras.uncatalogued_item(Current.account, { description: name, unit_price: params[:price], kind: params[:kind] },
                                                   current_user)
    return render(json: { error: 'No se pudo guardar el producto.' }, status: :unprocessable_entity) unless item

    describe(item)
    render json: { catalog_item: item_json(item) }, status: :created
  end

  private

  # Qué es y qué incluye: lo dice la IA junto al precio (TrackingCampaigns::OfferProducts.lines). Solo si no tenía.
  def describe(item)
    text = params[:description].to_s.squish.first(500)
    item.update(description: text) if text.present? && item.description.blank? && item.uncatalogued?
  end

  def item_json(item)
    { id: item.id, name: item.name, price: item.price.to_f, currency: item.currency, description: item.description,
      catalog_status: item.catalog_status, image_url: nil }
  end
end
