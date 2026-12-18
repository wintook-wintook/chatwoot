# frozen_string_literal: true

require 'csv'

# Inventario de unidades — el archivo que sube la empresa, como tabla (2026-12-17): Excel (.xlsx) o CSV como lo guarde su
# Excel (coma, punto y coma, tabulador; UTF-8, Windows o «Texto Unicode»; con «sep=;» arriba). Antes solo leía comas en
# UTF-8: con punto y coma creaba unidades en blanco sin avisar.
#
#   UnitSales::SheetFile.new(texto).rows → [[1, ['Marca', 'Precio']], [2, ['Kia', '230000']]]   [número de renglón, celdas]
# Sin los renglones vacíos. Lanza UnitSales::SheetFile::Invalid con lo que hay que hacer.
class UnitSales::SheetFile
  Invalid = Class.new(StandardError)
  MAX_ROWS = 5_000
  SEPARATORS = [',', ';', "\t", '|'].freeze
  OLD_EXCEL = "\xD0\xCF\x11\xE0".b

  def initialize(data)
    @data = data.to_s.b
  end

  def rows
    @rows ||= begin
      list = read.reject { |_, cells| cells.all?(&:blank?) }
      raise Invalid, 'El archivo está vacío.' if list.empty?
      raise Invalid, "El archivo trae más de #{MAX_ROWS} renglones: divídelo." if list.size > MAX_ROWS + 1

      list
    end
  end

  private

  def read
    raise Invalid, 'Es un Excel de los de antes (.xls): guárdalo como «Libro de Excel (.xlsx)» y súbelo.' if @data.start_with?(OLD_EXCEL)
    return xlsx if @data.start_with?("PK\x03\x04".b)

    csv
  rescue Receivables::XlsxReader::Invalid, Zlib::Error, CSV::MalformedCSVError => e
    raise Invalid, "No se pudo leer el archivo (#{e.message}). Guárdalo como Excel (.xlsx) y súbelo."
  end

  def xlsx
    Receivables::XlsxReader.numbered_rows(@data).map { |number, cells| [number, cells.map { |cell| text_of(cell) }] }
  end

  # Excel guarda todos los números con decimales: 2013.0 → «2013».
  def text_of(cell)
    return cell.to_s.squish unless cell.is_a?(Float)

    cell == cell.truncate ? cell.to_i.to_s : cell.to_s
  end

  def csv
    text = decoded
    first = text.lines.first.to_s
    skipped = first.match?(/\Asep=./i) ? 1 : 0
    text = text.lines.drop(skipped).join
    CSV.parse(text, col_sep: separator(text)).each_with_index.map { |cells, i| [i + 1 + skipped, cells.map { |cell| cell.to_s.squish }] }
  end

  def decoded
    text = utf16 || @data.dup.force_encoding('UTF-8')
    text = @data.dup.force_encoding('Windows-1252').encode('UTF-8', invalid: :replace, undef: :replace) unless text.valid_encoding?
    text.delete_prefix("\uFEFF").gsub(/\r\n?/, "\n")
  end

  def utf16
    encoding = { "\xFF\xFE".b => 'UTF-16LE', "\xFE\xFF".b => 'UTF-16BE' }[@data[0, 2]]
    encoding && @data.dup.force_encoding(encoding).encode('UTF-8', invalid: :replace, undef: :replace)
  end

  # El que más columnas arma en los primeros renglones (fuera de comillas: «"229,000"» no cuenta).
  def separator(text)
    lines = text.lines.first(10).map { |line| line.gsub(/"[^"]*"/, '') }
    SEPARATORS.max_by { |sep| [lines.map { |line| line.count(sep) }.max.to_i, -SEPARATORS.index(sep)] }
  end
end
