# frozen_string_literal: true

# Plan-Venta-Unidades U2 — la búsqueda del agente (Atención a prospectos › habilidad «Unidades»), con lo que aprendió
# Seminuevos Valera en el 1.0: busca EXACTO (el código, no el modelo), solo las disponibles, por palabras con los
# «también le dicen» del tipo y de sus valores, rangos y orden. Si no hay, lo más parecido, diciendo qué se aflojó.
#
#   UnitSales::AgentSearch.new(account, type_ids: [3]).call(words: 'troca gris', price: { 'max' => 250_000 },
#                                                           ranges: { 'year' => { 'min' => 2020 } }, sort: 'cheapest')
#   también: type (nombre del tipo), offset y limit (3; hasta 20)
#   → { units: [InventoryUnit…], total: 4, relaxed: [] | ['precio hasta 300000'], unknown: ['ferrari'] }
class UnitSales::AgentSearch
  # Palabras que no dicen qué unidad busca.
  STOP = %w[de del la las el los lo un una uno unos unas y o con sin en que para por a al me mi mis tu tus su sus se
            tienen tienes tiene hay algo alguna alguno algun busco buscando quiero quisiera ocupo necesito interesa
            precio precios color colores modelo marca ano anio tipo mas menos barato barata caro cara nuevo nueva
            disponible disponibles venta vendes venden informes info favor gracias hola buenas buenos dias tardes].freeze
  RELAX = 1.2
  YEAR_SLACK = 2
  SEARCHABLE = "translate(lower(inventory_units.title || ' ' || inventory_units.values::text), 'áéíóúüñ', 'aeiouun')"

  attr_reader :types

  def initialize(account, type_ids: [])
    @account = account
    scope = UnitType.active.ordered.where(account_id: account.id)
    scope = scope.where(id: type_ids) if type_ids.present?
    @types = scope.to_a
  end

  def call(params = {})
    params = params.to_h.symbolize_keys
    query = query_for(params)
    relaxed = []
    scope = relation(query)
    scope, relaxed = loosen(query) if scope.none?
    limit = (params[:limit] || 3).to_i.clamp(1, 20) # 20: «mándame todo el inventario» (Motor2::Skills::Units::LIST_MAX)
    { units: sorted(scope, params[:sort]).offset(params[:offset].to_i).limit(limit).to_a, total: scope.count,
      relaxed: relaxed, unknown: query[:unknown], gone: query[:gone], types: query[:types] }
  end

  def self.plain(text) = I18n.transliterate(text.to_s).downcase.gsub(/[^a-z0-9.]+/, ' ').squish

  private

  def query_for(params)
    parse(params[:words], params[:type]).merge(price: clean_range(params[:price]),
                                               ranges: params[:ranges].to_h.transform_values { |range| clean_range(range) }.compact_blank)
  end

  # Lo que dijo, en: tipos, valores por sinónimo («troca» → Pick up), palabras sueltas y las que no existen en el inventario.
  def parse(words, type)
    text = " #{self.class.plain(words)} "
    chosen = types_named(text, type)
    values = []
    @types.flat_map(&:fields).each { |field| text = take_values(text, field, values) }
    tokens = tokens_of(text)
    unknown = tokens.reject { |w| anywhere?(w) }
    gone = (tokens - unknown).reject { |w| anywhere?(w, InventoryUnit.available) }
    { types: chosen, values: values.uniq, tokens: tokens, unknown: unknown, gone: gone }
  end

  def tokens_of(text) = text.split.reject { |w| STOP.include?(w) || w.size < 2 }.uniq.map { |w| singular(w) }

  # «grises» → «gris», «sedanes» → «sedan»: solo si la palabra tal cual no está en el inventario y sin la s sí (el
  # plural general rompía cosas en el 1.0: «unos» con el modelo «Uno»).
  def singular(word)
    return word if word.size < 4 || anywhere?(word)

    [word.delete_suffix('es'), word.delete_suffix('s')].uniq.find { |stem| stem != word && stem.size >= 3 && anywhere?(stem) } || word
  end

  # El tipo por nombre, plural o «también le dicen» (se quita del texto); sin nombrar ninguno, todos.
  def types_named(text, type)
    wanted = self.class.plain(type)
    @types.select do |unit_type|
      names = unit_type.names.map { |n| self.class.plain(n) }
      said = names.find { |n| text.include?(" #{n} ") }
      text.sub!(" #{said} ", ' ') if said
      said || names.include?(wanted)
    end
  end

  # Un valor de lista nombrado tal cual o por su sinónimo: «pick up», «troca» → «pick up».
  def take_values(text, field, values)
    value_words(field).each do |value, word|
      next unless text.include?(" #{word} ")

      text = text.sub(" #{word} ", ' ')
      values << value
    end
    text
  end

  # [[valor, palabra]] de un campo: sus opciones y sus «también le dicen», las más largas primero.
  def value_words(field)
    pairs = field['options'].to_a.map { |o| [o, o] } + field['aliases'].to_h.flat_map { |value, words| Array(words).map { |w| [value, w] } }
    pairs.map { |value, word| [self.class.plain(value), self.class.plain(word)] }.reject { |_, w| w.blank? }.sort_by { |_, w| -w.size }
  end

  def anywhere?(word, scope = InventoryUnit)
    scope.where(account_id: @account.id).exists?(["#{SEARCHABLE} LIKE ?", "%#{like(word)}%"])
  end

  def relation(query)
    type_ids = (query[:types].presence || @types).map(&:id)
    scope = InventoryUnit.available.where(account_id: @account.id, unit_type_id: type_ids)
    (query[:values] + query[:tokens]).each { |word| scope = scope.where("#{SEARCHABLE} LIKE ?", "%#{like(word)}%") }
    scope = by_price(scope, query[:price])
    query[:ranges].each { |key, range| scope = by_range(scope, key, range) }
    scope
  end

  # Sin resultados: lo más parecido, un paso a la vez, diciendo qué se aflojó. Las palabras se sueltan de una en una
  # (Motor2 2026-12-22): «jetta blanco» sin un Jetta blanco da los Jetta de otro color, no las primeras del inventario.
  def loosen(query)
    relaxed = []
    steps.each do |step|
      while (note = send(step, query))
        relaxed << note
        scope = relation(query)
        return [scope, relaxed] if scope.exists?
        break unless step == :drop_word
      end
    end
    [relation(query), []]
  end

  def steps = %i[drop_unknown widen_price widen_years drop_word]

  # Lo que no existe en el inventario, o ya se vendió o apartó.
  def drop_unknown(query)
    missing = query[:unknown] + query[:gone]
    return if missing.empty?

    query[:tokens] -= missing
    [("no hay #{query[:unknown].join(', ')}" if query[:unknown].any?),
     ("#{query[:gone].join(', ')} ya no está disponible" if query[:gone].any?)].compact.join('; ')
  end

  def widen_price(query)
    max = query[:price]['max']
    return unless max

    query[:price]['max'] = (max * RELAX).round
    "precio hasta #{query[:price]['max']}"
  end

  def widen_years(query)
    keys = query[:ranges].keys.select { |key| year_key?(key) }
    return if keys.empty?

    keys.each do |key|
      range = query[:ranges][key]
      range['min'] -= YEAR_SLACK if range['min']
      range['max'] += YEAR_SLACK if range['max']
    end
    "años cercanos (±#{YEAR_SLACK})"
  end

  # Suelta la palabra que más unidades comparten (el color, «automático»): la que queda es la que dice qué busca
  # (la marca o el modelo). Con un empate, la última que dijo.
  def drop_word(query)
    words = query[:tokens] + query[:values]
    return if words.empty?

    word = words.reverse.max_by { |w| available_with(w) }
    query[:tokens] -= [word]
    query[:values] -= [word]
    "sin «#{word}»"
  end

  def available_with(word)
    InventoryUnit.available.where(account_id: @account.id).where("#{SEARCHABLE} LIKE ?", "%#{like(word)}%").count
  end

  def year_key?(key) = @types.any? { |t| (f = t.field(key)) && ContactTrackings::SheetNumbers.kind(f['label']) == :year }

  def by_price(scope, range)
    scope = scope.where(price: range['min']..) if range['min']
    scope = scope.where(price: ..range['max']) if range['max']
    scope
  end

  # La llave sale de los campos del tipo, así que va segura al SQL.
  def by_range(scope, key, range)
    return scope unless @types.any? { |t| t.field(key) }

    value = "CASE WHEN (inventory_units.values ->> '#{key}') ~ :re THEN (inventory_units.values ->> '#{key}')::numeric END"
    scope = scope.where("#{value} >= :n", re: UnitSales::Search::NUMERIC, n: range['min']) if range['min']
    scope = scope.where("#{value} <= :n", re: UnitSales::Search::NUMERIC, n: range['max']) if range['max']
    scope
  end

  # cheapest · priciest · newest (el año más reciente, si el tipo tiene año) · si no, lo último que llegó.
  def sorted(scope, sort)
    case sort.to_s
    when 'cheapest' then scope.order(Arel.sql('price ASC NULLS LAST, id DESC'))
    when 'priciest' then scope.order(Arel.sql('price DESC NULLS LAST, id DESC'))
    when 'newest' then newest(scope)
    else scope.order(listed_on: :desc, id: :desc)
    end
  end

  def newest(scope)
    key = @types.flat_map(&:fields).find { |f| f['type'] == 'number' && ContactTrackings::SheetNumbers.kind(f['label']) == :year }&.dig('key')
    return scope.order(listed_on: :desc, id: :desc) unless key

    scope.order(Arel.sql("CASE WHEN (inventory_units.values ->> '#{key}') ~ '^[0-9]+$' " \
                         "THEN (inventory_units.values ->> '#{key}')::int END DESC NULLS LAST, id DESC"))
  end

  def clean_range(range)
    range.to_h.stringify_keys.slice('min', 'max').transform_values { |v| UnitSales::Values.number(v.to_s) }.compact
  end

  def like(word) = ActiveRecord::Base.sanitize_sql_like(word)
end
