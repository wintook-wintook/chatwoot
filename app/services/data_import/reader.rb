# M0 (docs/dali_terceros_y_correo_plan.md §5): lee el archivo de contactos como lo guardan las personas.
#   DataImport::Reader.new(data_import).rows → [[fila original (CSV::Row), { 'name' => …, 'phone_number' => … }], …]
# Encabezados en español o inglés, con o sin acentos y mayúsculas; separado por coma, punto y coma o tabulador.
# Si no hay de dónde sacar contactos truena con Unreadable y el motivo, en vez de crear contactos vacíos.
class DataImport::Reader
  class Unreadable < StandardError; end

  HEADERS = {
    'name' => ['name', 'nombre', 'nombre completo', 'nombre y apellido', 'nombre del contacto', 'full name'],
    'email' => ['email', 'e-mail', 'mail', 'correo', 'correo electronico', 'email address'],
    'phone_number' => ['phone_number', 'phone number', 'phone', 'telefono', 'numero de telefono', 'telefono celular', 'celular', 'movil', 'whatsapp'],
    'identifier' => %w[identifier identificador],
    'company' => %w[company empresa compania],
    'city' => %w[city ciudad]
  }.freeze
  IDENTITY = %w[email phone_number identifier].freeze
  SEPARATORS = [',', ';', "\t"].freeze
  BOM = "\xEF\xBB\xBF".freeze
  EXCEL = ["PK\x03\x04".b, "\xD0\xCF\x11\xE0".b].freeze

  def initialize(data_import)
    @data_import = data_import
  end

  def rows
    unreadable!(:no_columns) unless IDENTITY.intersect?(names.values)

    found = table.reject { |row| row.fields.all?(&:blank?) }
    unreadable!(:empty) if found.empty?
    found.map { |row| [row, canonical(row)] }
  end

  delegate :headers, to: :table

  private

  def unreadable!(key) = raise(Unreadable, I18n.t("data_import.unreadable.#{key}"))

  def table
    @table ||= begin
      unreadable!(:excel) if EXCEL.any? { |mark| raw.b.start_with?(mark) }
      unreadable!(:empty) if text.blank?
      CSV.parse(text, headers: true, col_sep: separator)
    end
  end

  def raw = @raw ||= @data_import.import_file.download

  # Lo que no es UTF-8 se quita sin tronar.
  def text
    @text ||= begin
      utf8 = raw.dup.force_encoding('UTF-8')
      utf8 = utf8.encode('UTF-16le', invalid: :replace, replace: '').encode('UTF-8') unless utf8.valid_encoding?
      utf8.delete_prefix(BOM)
    end
  end

  # El que más aparece en los encabezados.
  def separator
    line = text.each_line.find(&:present?).to_s.gsub(/"[^"]*"/, '')
    SEPARATORS.max_by { |mark| [line.count(mark), -SEPARATORS.index(mark)] }
  end

  # { encabezado del archivo => campo }. El nombre exacto manda, y un atributo propio de la cuenta se respeta.
  def names
    @names ||= HEADERS.each_with_object({}) do |(field, options), out|
      header = headers.include?(field) ? field : headers.find { |item| options.include?(plain(item)) && own_attributes.exclude?(item) }
      out[header] = field if header
    end
  end

  def own_attributes
    @own_attributes ||= @data_import.account.custom_attribute_definitions.where(attribute_model: 'contact_attribute').pluck(:attribute_key)
  end

  def plain(header) = I18n.transliterate(header.to_s, locale: :en).downcase.squish

  def canonical(row)
    values = row.to_h.transform_keys { |header| names[header] || header }.with_indifferent_access
    IDENTITY.each { |field| values[field] = values[field].to_s.strip.presence if values.key?(field) }
    values
  end
end
