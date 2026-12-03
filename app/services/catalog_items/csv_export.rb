require 'csv'

# Productos y servicios › Exportar: todo el catálogo con las columnas de CatalogItems::CsvFields (las mismas que
# acepta «Importar»), para corregir en Excel y volver a importar.
class CatalogItems::CsvExport
  def initialize(account, show_cost:)
    @account = account
    @show_cost = show_cost
  end

  def call
    lists = CatalogItems::CsvFields.other_lists(@account)
    CSV.generate do |csv|
      csv << CatalogItems::CsvFields.columns(lists)
      items.each { |item| csv << CatalogItems::CsvFields.row(item, lists, @show_cost) }
    end
  end

  private

  def items
    @account.catalog_items.ordered.includes(:tax_rate, :list_prices, kit_components: :component)
  end
end
