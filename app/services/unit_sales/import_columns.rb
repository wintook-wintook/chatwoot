# frozen_string_literal: true

# Inventario de unidades — qué es cada columna del archivo (2026-12-17). Busca el renglón de los títulos (puede haber otros
# arriba) y reconoce cada título: tal cual, por cómo se le dice («NO.» → Clave, «Estatus» → Estado) o con una letra mal
# («TRANSIMISION»). «Modelo» con puros años es el Año. Lo que no reconoce lo elige el usuario en la pantalla.
#
#   columns = UnitSales::ImportColumns.new(tipo, filas, mapping: { '0' => 'code', '3' => '' })
#   columns.header_row → el lugar del renglón de títulos (nil: no reconoció ninguno)
#   columns.mapping    → { 0 => 'code', 1 => 'f:brand' }   'f:' es un campo del tipo
#   columns.list       → [{ index:, header:, samples:, target:, hint: }]   para la pantalla
#   columns.targets    → [{ key: 'price', label: 'Precio' }, …]
class UnitSales::ImportColumns
  BASE = { 'code' => 'Clave', 'custom_title' => 'Título', 'status' => 'Estado', 'price' => 'Precio', 'currency' => 'Moneda',
           'location' => 'Ubicación', 'map_url' => 'Liga mapa', 'description' => 'Descripción' }.freeze
  ALIASES = {
    'code' => ['no', 'num', 'numero', 'id', 'codigo', 'folio', 'stock', 'no inventario', 'num inventario', 'numero de inventario'],
    'custom_title' => %w[nombre], 'status' => %w[estatus status disponibilidad],
    'price' => ['precio venta', 'precio de venta', 'precio contado', 'precio de contado', 'precio lista', 'precio de lista'],
    'currency' => %w[divisa], 'location' => %w[ubicacion sucursal], 'map_url' => ['mapa', 'liga de mapa', 'google maps'],
    'description' => %w[comentarios observaciones notas detalles]
  }.freeze
  # Por la clave del campo: así se llaman en las plantillas (UnitSales::Presets).
  FIELD_ALIASES = {
    'brand' => ['marca'], 'model' => %w[submarca modelo linea], 'year' => ['ano', 'ano modelo', 'modelo ano'],
    'km' => %w[km kms kilometros kilometraje recorrido], 'transmission' => %w[trans transmision caja],
    'vin' => ['vin', 'serie', 'no serie', 'no de serie', 'num serie', 'numero de serie', 'niv'],
    'owners' => %w[duenos propietarios], 'fuel' => %w[gasolina combustible], 'body' => %w[carroceria]
  }.freeze
  YEARS = (1950..2100)
  SCAN = 10
  SAMPLES = 3

  attr_reader :header_row

  def initialize(type, rows, mapping: nil)
    @type = type
    @rows = rows
    @header_row = find_header
    @custom = mapping.to_h.transform_keys(&:to_i) if mapping
  end

  def headers = @header_row ? @rows[@header_row].last : []

  def body = @header_row ? @rows.drop(@header_row + 1) : []

  def mapping
    @mapping ||= @custom ? chosen : detected
  end

  def list
    headers.each_index.filter_map do |index|
      values = values_at(index)
      next if headers[index].blank? && values.empty?

      { index: index, header: headers[index].presence || "Columna #{index + 1}", samples: values.uniq.first(SAMPLES),
        target: mapping[index], hint: hint(index, values) }.compact
    end
  end

  def targets
    base = BASE.map { |key, label| { key: key, label: key == 'location' ? @type.location_label : label } }
    base + @type.fields.map { |field| { key: "f:#{field['key']}", label: field['label'] } }
  end

  # «¿Qué es la columna?», sin acentos ni signos: «NO.» → «no».
  def self.plain(text) = I18n.transliterate(text.to_s).downcase.gsub(/[^a-z0-9²]+/, ' ').squish

  private

  def plain(text) = self.class.plain(text)

  def values_at(index) = body.first(200).filter_map { |_, cells| cells[index].presence }

  # El renglón con más títulos reconocidos, entre los primeros.
  def find_header
    known = @rows.first(SCAN).map { |_, cells| cells.count { |cell| exact(cell) || similar(cell) } }
    known.index(known.max) if known.max.positive?
  end

  # Lo que eligió el usuario: solo columnas y destinos que existen, uno por destino.
  def chosen
    keys = targets.pluck(:key)
    @custom.select { |index, target| headers[index] && keys.include?(target) }.to_a.uniq(&:last).to_h
  end

  # Primero lo que coincide tal cual; después lo parecido, sin repetir destino.
  def detected
    result = {}
    %i[named exact similar].each do |how|
      headers.each_with_index do |header, index|
        target = result[index] ? nil : recognize(how, header, index)
        result[index] = target if target && result.values.exclude?(target)
      end
    end
    result.sort.to_h
  end

  def recognize(how, header, index)
    return if header.blank?
    return 'f:year' if years_column?(header, index)

    how == :named ? names[plain(header)] : send(how, header)
  end

  # En México el «modelo» de un auto suele ser el año.
  def years_column?(header, index)
    return false unless plain(header) == 'modelo' && @type.field('year') && names['modelo'].nil?

    values = values_at(index)
    values.any? && values.all? { |value| value.match?(/\A\d{4}\z/) && YEARS.cover?(value.to_i) }
  end

  # Los nombres propios del tipo y de las columnas de siempre (los que trae el archivo que se descarga).
  def names
    @names ||= targets.reverse.to_h { |target| [plain(target[:label]), target[:key]] }
                      .merge(plain(@type.identifier_label) => 'code')
  end

  def synonyms
    @synonyms ||= begin
      fields = @type.fields.flat_map { |field| FIELD_ALIASES.fetch(field['key'], []).map { |word| [word, "f:#{field['key']}"] } }
      base = ALIASES.flat_map { |key, words| words.map { |word| [word, key] } }
      (fields + base).reverse.to_h.merge(names)
    end
  end

  def exact(header) = synonyms[plain(header)]

  # Una o dos letras de diferencia en títulos largos («transimision», «presio»).
  def similar(header)
    word = plain(header)
    return if word.length < 5

    limit = word.length >= 8 ? 2 : 1
    found = synonyms.keys.select { |name| name.length >= 5 }.min_by { |name| DidYouMean::Levenshtein.distance(word, name) }
    synonyms[found] if found && DidYouMean::Levenshtein.distance(word, found) <= limit
  end

  def list_field(target)
    field = @type.field(target.to_s.delete_prefix('f:')) if target.to_s.start_with?('f:')
    field if field.to_h['type'] == 'list' && field['options'].present?
  end

  # La columna se llama igual que una lista, pero trae otra cosa («TIPO»: Escape, Journey).
  def hint(index, values)
    field = list_field(mapping[index])
    return if field.nil? || values.empty?

    options = field['options'].map { |option| plain(option) }
    return if values.any? { |value| options.include?(plain(value)) }

    "Sus datos no son de «#{field['label']}» (#{field['options'].first(4).join(', ')}…). Revisa si es otro campo."
  end
end
