# CrmZeus O1 — tipo de cliente, calificación, giro, origen, zona y cobrador.
#
#   GET /crm/lookups?kind=rating · POST /crm/lookups · PATCH/DELETE /crm/lookups/:id
class Api::V1::Accounts::Crm::LookupsController < Api::V1::Accounts::Crm::CatalogBaseController
  private

  def relation
    scope = Current.account.crm_lookups
    ClientFiles::Categories.for(Current.account) if params[:kind] == 'file_category' # las de base, la primera vez
    CrmLookup.kinds.key?(params[:kind].to_s) ? scope.where(kind: params[:kind]) : scope
  end

  # El catálogo (kind) se fija al crear: cambiarlo dejaría organizaciones apuntando al equivocado.
  def record_params
    fields = %i[name is_default position active for_distributors] # for_distributors: solo listas de precios
    params.require(:lookup).permit(*(@record ? fields : [:kind, *fields]))
  end

  def record_json(record)
    Crm::CatalogJson.lookup(record)
  end

  def usage_column
    "#{@record.kind}_id"
  end

  # Listas de precios (precios de artículos y partidas cotizadas) y grupos de líneas se usan en artículos y
  # cotizaciones, no en organizaciones.
  def usage_parts(record)
    return price_list_parts(record) if record.price_list?
    return [[CrmArticleLine.where(account_id: record.account_id, group_id: record.id).count, 'línea', 'líneas']] if record.line_group?
    return [[ClientFile.where(account_id: record.account_id, category_id: record.id).count, 'archivo', 'archivos']] if record.file_category?

    super
  end

  def price_list_parts(record)
    prices = CrmArticlePrice.where(account_id: record.account_id, price_list_id: record.id).count
    quotes = CrmQuoteItem.where(account_id: record.account_id, price_list_id: record.id).distinct.count(:quote_id)
    [[prices, 'precio de artículo', 'precios de artículos'], [quotes, 'cotización', 'cotizaciones']]
  end

  def deactivate_hint
    @record.price_list? ? 'desactívala en lugar de borrarla' : super
  end
end
