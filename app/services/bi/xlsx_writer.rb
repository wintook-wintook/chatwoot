# frozen_string_literal: true

# Tablero de control — un .xlsx sencillo sin gemas extra (como Receivables::XlsxReader lo lee): un ZIP sin comprimir con
# el XML de las hojas. Texto y números; la primera fila en negritas.
#
#   Bi::XlsxWriter.new.sheet('Tablero', [['Indicador', 'Valor'], ['Ventas', 1200.5]]).to_s
class Bi::XlsxWriter
  def initialize
    @sheets = []
  end

  def sheet(name, rows)
    @sheets << [name.to_s.gsub(%r{[\[\]:*?/\\]}, ' ').first(31).presence || "Hoja#{@sheets.size + 1}", rows]
    self
  end

  def to_s
    files = { '[Content_Types].xml' => content_types, '_rels/.rels' => root_rels, 'xl/workbook.xml' => workbook,
              'xl/_rels/workbook.xml.rels' => workbook_rels, 'xl/styles.xml' => styles }
    @sheets.each_with_index { |(_, rows), i| files["xl/worksheets/sheet#{i + 1}.xml"] = sheet_xml(rows) }
    zip(files)
  end

  private

  def esc(text) = text.to_s.encode(xml: :text).gsub(/[\x00-\x08\x0B\x0C\x0E-\x1F]/, '')

  def sheet_xml(rows)
    body = rows.each_with_index.map do |row, r|
      cells = Array(row).each_with_index.map { |value, c| cell(value, "#{col(c)}#{r + 1}", r.zero?) }.join
      "<row r=\"#{r + 1}\">#{cells}</row>"
    end.join
    '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>' \
      '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">' \
      "<sheetData>#{body}</sheetData></worksheet>"
  end

  def cell(value, ref, bold)
    style = bold ? ' s="1"' : ''
    return "<c r=\"#{ref}\"#{style}/>" if value.nil?
    return "<c r=\"#{ref}\"#{style}><v>#{value}</v></c>" if value.is_a?(Numeric)

    "<c r=\"#{ref}\" t=\"inlineStr\"#{style}><is><t xml:space=\"preserve\">#{esc(value)}</t></is></c>"
  end

  def col(index)
    name = +''
    index += 1
    while index.positive?
      index, rem = (index - 1).divmod(26)
      name.prepend((65 + rem).chr)
    end
    name
  end

  def content_types
    sheets = @sheets.each_index.map do |i|
      "<Override PartName=\"/xl/worksheets/sheet#{i + 1}.xml\" " \
        'ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'
    end.join
    '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>' \
      '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">' \
      '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>' \
      '<Default Extension="xml" ContentType="application/xml"/>' \
      '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>' \
      '<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>' \
      "#{sheets}</Types>"
  end

  def root_rels
    '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>' \
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">' \
      '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" ' \
      'Target="xl/workbook.xml"/></Relationships>'
  end

  def workbook
    sheets = @sheets.each_with_index.map { |(name, _), i| "<sheet name=\"#{esc(name)}\" sheetId=\"#{i + 1}\" r:id=\"rId#{i + 1}\"/>" }.join
    '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>' \
      '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" ' \
      'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">' \
      "<sheets>#{sheets}</sheets></workbook>"
  end

  def workbook_rels
    rels = @sheets.each_index.map do |i|
      "<Relationship Id=\"rId#{i + 1}\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet\" " \
        "Target=\"worksheets/sheet#{i + 1}.xml\"/>"
    end.join
    styles_rel = "<Relationship Id=\"rId#{@sheets.size + 1}\" " \
                 'Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>'
    '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>' \
      "<Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\">#{rels}#{styles_rel}</Relationships>"
  end

  def styles
    '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>' \
      '<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">' \
      '<fonts count="2"><font><sz val="11"/><name val="Calibri"/></font><font><b/><sz val="11"/><name val="Calibri"/></font></fonts>' \
      '<fills count="1"><fill><patternFill patternType="none"/></fill></fills>' \
      '<borders count="1"><border><left/><right/><top/><bottom/><diagonal/></border></borders>' \
      '<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>' \
      '<cellXfs count="2"><xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>' \
      '<xf numFmtId="0" fontId="1" fillId="0" borderId="0" xfId="0" applyFont="1"/></cellXfs></styleSheet>'
  end

  # ZIP «stored» (sin comprimir): encabezado local + datos por archivo, directorio central y fin.
  def zip(files)
    out = +''.b
    central = +''.b
    files.each do |name, content|
      data = content.b
      crc = Zlib.crc32(data)
      central << central_entry(name, data, crc, out.bytesize)
      out << local_entry(name, data, crc)
    end
    start = out.bytesize
    out << central << [0x06054b50, 0, 0, files.size, files.size, central.bytesize, start, 0].pack('VvvvvVVv')
  end

  def local_entry(name, data, crc)
    [0x04034b50, 20, 0x0800, 0, 0, 0, crc, data.bytesize, data.bytesize, name.bytesize, 0].pack('VvvvvvVVVvv') + name.b + data
  end

  def central_entry(name, data, crc, offset)
    [0x02014b50, 20, 20, 0x0800, 0, 0, 0, crc, data.bytesize, data.bytesize, name.bytesize, 0, 0, 0, 0, 0, offset]
      .pack('VvvvvvvVVVvvvvvVV') + name.b
  end
end
