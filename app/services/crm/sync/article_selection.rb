# frozen_string_literal: true

# CrmZeus S2 — qué artículos del ERP se traen (filtros de Crm::Sync::Selection) y, solo CONTPAQi, su Clasificación 1
# (`classification_id`). Los kits van al final: necesitan a sus componentes.
class Crm::Sync::ArticleSelection < Crm::Sync::Selection
  private

  def index(code) = @reader.article_index(code: code, classification_id: @filters[:classification_id])
  def fetch(ids) = @reader.articles(ids)
  def linked = @account.catalog_items.where.not(erp_id: nil)
  def retired_ids = Crm::Sync::ArticleRetirement.retired(linked).pluck(:erp_id)
  def group(row) = row['kit'] ? 1 : 0
end
