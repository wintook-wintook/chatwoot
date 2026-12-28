# frozen_string_literal: true

# Plan-Venta-Unidades U2 — la búsqueda del agente (Atención a prospectos › habilidad «Unidades»), con lo que aprendió
# Seminuevos Valera en el 1.0: busca EXACTO (el código, no el modelo), solo las disponibles, por palabras con los
# «también le dicen» del tipo y de sus valores, rangos y orden. Si no hay, lo más parecido, diciendo qué se aflojó.
#
#   UnitSales::AgentSearch.new(account, type_ids: [3]).call(words: 'troca gris', price: { 'max' => 250_000 },
#                                                           ranges: { 'year' => { 'min' => 2020 } }, sort: 'cheapest')
#   también: type (nombre del tipo), except (ids que ya se le dieron), offset, limit (3; hasta 20) y similar: false (solo lo
#   que pidió, sin aflojar)
#   → { units: [InventoryUnit…], total: 4, left: 4 (sin los de except), relaxed: [] | ['precio hasta 300000'],
#       unknown: ['ferrari'], corrected: { 'toyta' => 'toyota' } }
# 2026-12-24: plurales, género y faltas de dedo (UnitSales::Words); lo parecido debe compartir algo de lo que pidió: si lo
# único que dijo no existe, no hay parecido (antes salían las primeras del inventario). De una ya vendida, las de su clase.
class UnitSales::AgentSearch
  include UnitSales::AgentWords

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
    scope, relaxed = matching(query, params[:similar] != false)
    limit = (params[:limit] || 3).to_i.clamp(1, 20) # 20: «mándame todo el inventario» (Motor2::Skills::Units::LIST_MAX)
    fresh = params[:except].present? ? scope.where.not(id: params[:except]) : scope
    { units: sorted(fresh, params[:sort]).offset(params[:offset].to_i).limit(limit).to_a, total: scope.count, left: fresh.count,
      relaxed: relaxed }.merge(query.slice(:unknown, :gone, :types, :corrected))
  end

  # Lo que cumple o, si no hay y se vale, lo más parecido.
  def matching(query, similar)
    scope = relation(query)
    scope.none? && similar ? loosen(query) : [scope, []]
  end
  private :matching

  def self.plain(text) = I18n.transliterate(text.to_s).downcase.gsub(/[^a-z0-9.]+/, ' ').squish

  private

  def query_for(params)
    parse(params[:words], params[:type]).merge(price: clean_range(params[:price]),
                                               ranges: params[:ranges].to_h.transform_values { |range| clean_range(range) }.compact_blank)
  end

  def anywhere?(word, scope = InventoryUnit)
    with_word(scope.where(account_id: @account.id), word).exists?
  end

  # La palabra en masculino o femenino («camioneta blanca» con el color «Blanco»).
  def with_word(scope, word)
    scope.where(["#{SEARCHABLE} LIKE ANY (ARRAY[?])", UnitSales::Words.either(word).map { |form| "%#{like(form)}%" }])
  end

  def relation(query)
    type_ids = (query[:types].presence || @types).map(&:id)
    scope = InventoryUnit.available.where(account_id: @account.id, unit_type_id: type_ids)
    (query[:values] + query[:tokens]).each { |word| scope = with_word(scope, word) }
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
        return [InventoryUnit.none, relaxed] unless criteria?(query)

        scope = relation(query)
        return [scope, relaxed] if scope.exists?
        break unless step == :drop_word
      end
    end
    [InventoryUnit.none, relaxed]
  end

  # Queda algo de lo que pidió con qué comparar (un tipo solo cuenta si la empresa vende varios).
  def criteria?(query)
    (query[:values] + query[:tokens]).any? || query[:price].any? || query[:ranges].any? || (query[:types].any? && @types.size > 1)
  end

  def steps = %i[drop_unknown widen_price widen_years drop_word]

  # Lo que no existe en el inventario, o ya se vendió o apartó.
  def drop_unknown(query)
    missing = query[:unknown] + query[:gone]
    return if missing.empty?

    query[:tokens] -= missing
    query[:values] |= query[:gone].filter_map { |word| category_of(word) }
    [("no hay #{query[:unknown].join(', ')}" if query[:unknown].any?),
     ("#{query[:gone].join(', ')} ya no está disponible" if query[:gone].any?)].compact.join('; ')
  end

  # La clase de la que ya se vendió (su primer campo de lista: «Pick up», «Departamento», «Campestre»): lo parecido es de esa.
  def category_of(word)
    unit = with_word(InventoryUnit.where(account_id: @account.id, unit_type_id: @types.map(&:id)), word).order(id: :desc).first
    return unless unit

    field = unit.unit_type.fields.find { |f| f['type'] == 'list' }
    self.class.plain(unit.values[field['key']]).presence if field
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
    with_word(InventoryUnit.available.where(account_id: @account.id), word).count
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
