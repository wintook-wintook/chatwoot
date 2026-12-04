# CrmZeus A1 — impuestos (IVA, exento, retenciones de IVA e ISR, IEPS).
#
#   GET /crm/taxes · POST /crm/taxes · PATCH/DELETE /crm/taxes/:id
class Api::V1::Accounts::Crm::TaxesController < Api::V1::Accounts::Crm::CatalogBaseController
  private

  def relation
    Current.account.crm_taxes
  end

  def record_params
    params.require(:tax).permit(:name, :tax_type, :percent, :is_default, :active)
  end

  def record_json(record)
    Crm::CatalogJson.tax(record)
  end

  # Artículos y cotizaciones (partidas o totales): al borrarlo las cotizaciones perderían la liga (FK on_delete: :nullify).
  def usage_parts(record)
    articles = CrmArticleTax.where(account_id: record.account_id, tax_id: record.id).count
    [[articles, 'artículo', 'artículos'], [quotes_with_tax(record), 'cotización', 'cotizaciones']]
  end

  def quotes_with_tax(record)
    in_items = CrmQuoteItem.where(id: CrmQuoteItemTax.where(tax_id: record.id).select(:item_id)).select(:quote_id)
    in_totals = CrmQuoteTax.where(tax_id: record.id).select(:quote_id)
    Current.account.crm_quotes.where(id: in_items).or(Current.account.crm_quotes.where(id: in_totals)).count
  end
end
