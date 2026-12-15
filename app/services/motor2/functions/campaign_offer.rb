# frozen_string_literal: true

# «Vendedor de campaña» — Ofrecer y Reactivar: los productos con su precio de promoción y la vigencia.
module Motor2::Functions::CampaignOffer
  # Ofrecer: los productos del Catálogo con su precio de promoción y la vigencia (TrackingCampaigns::OfferProducts).
  def offer_rows
    products = Array(answer(:products))
    return [] if products.empty? && answer(:valid_until).blank?

    rows = TrackingCampaigns::OfferProducts.lines(config.account, products, answer(:valid_until))
    rows.unshift('- Productos de la promoción (precio normal → de promoción):') if rows.any?
    [*rows, TrackingCampaigns::OfferProducts.vigencia_line(answer(:valid_until))].compact
  end

  # Para cotizar: el precio de promoción de ese producto mientras dure (Motor2::Skills::Quote).
  def promo_price_for(catalog_item)
    TrackingCampaigns::OfferProducts.promo_price(answer(:products), answer(:valid_until), catalog_item)
  end

  # Venció la promoción: su información y su precio ya no se dicen (con «$990, vigente hasta el 31» la IA la seguía ofreciendo).
  def over?
    until_day = answer(:valid_until)
    until_day.present? && TrackingCampaigns::CampaignKit::INTEREST_KINDS.include?(purpose) && !TrackingCampaigns::OfferProducts.active?(until_day)
  end
end
