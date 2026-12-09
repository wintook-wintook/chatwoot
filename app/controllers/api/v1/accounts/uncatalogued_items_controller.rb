# frozen_string_literal: true

# Cotización › ⋮ «Nuevo no catalogado» (2026-12-08): lo que se cotiza y no está en el catálogo se graba en el MISMO
# catálogo como «No catalogado» (catalog_status uncatalogued), para encontrarlo en la búsqueda y, después, convertirlo
# a catalogado (Catálogo › «No catalogados» o el ⋮ de la cotización) y que pase al sistema administrativo.
# Lo puede hacer quien cotiza (no necesita editar el catálogo). Si ya hay uno con ese nombre, se usa ese.
#   POST /uncatalogued_items { description, unit, unit_price, tax_rate_id, kind } → { catalog_item: {...} }
class Api::V1::Accounts::UncataloguedItemsController < Api::V1::Accounts::BaseController
  before_action :check_access

  def create
    item = Quotes::CatalogExtras.uncatalogued_item(Current.account, item_params, current_user)
    return render json: { error: 'Escribe qué vas a cotizar.' }, status: :unprocessable_entity unless item

    render json: { catalog_item: item_json(item) }, status: :created
  end

  private

  def check_access
    render_access_denied if !access_grant.case_area_allowed? || access_grant.distributor?
  end

  def item_params
    params.permit(:description, :unit, :unit_price, :tax_rate_id, :kind).to_h.symbolize_keys
  end

  # Lo que la cotización necesita para la partida (como CatalogItemsController#item_json).
  def item_json(item)
    { id: item.id, name: item.name, sku: item.sku, kind: item.kind, unit: item.unit, price: item.price.to_f,
      currency: item.currency, quote_price: item.quote_unit_price.to_f, tax_percent: item.quote_tax_percent.to_f,
      tax_rate_id: item.tax_rate_id, withholdings: item.quote_withholdings, extra_taxes: item.quote_extra_taxes,
      variable_price: item.variable_price, catalog_status: item.catalog_status, is_kit: item.is_kit, components: [] }
  end
end
