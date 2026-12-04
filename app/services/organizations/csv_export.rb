require 'csv'

# Organizaciones › Exportar: las de la pestaña y búsqueda actuales, con las columnas de Organizations::CsvFields
# (las mismas que acepta «Importar»), para corregir en Excel y volver a importar.
class Organizations::CsvExport
  def initialize(scope)
    @scope = scope
  end

  def call
    CSV.generate do |csv|
      csv << Organizations::CsvFields::COLUMNS
      @scope.includes(*Organizations::CsvFields::EXPORT_INCLUDES).ordered.each do |org|
        csv << Organizations::CsvFields.row(org)
      end
    end
  end
end
