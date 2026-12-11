# frozen_string_literal: true

# Plan-Venta-Unidades U1 — buscar en el Inventario de unidades (la pantalla; en la U2 también el agente).
#
#   UnitSales::Search.new(account, unit_type_id: 3, status: 'available', q: 'forte',
#                         fields: { 'year' => { 'min' => 2020 }, 'color' => { 'has' => 'gris' } },
#                         price: { 'min' => 100_000, 'max' => 250_000 }, sort: 'price_asc').relation
#
#   fields   por campo del tipo: número → min / max; texto o lista → has (la celda contiene la palabra: «gris» trae
#            «Gris plata»). Solo con un tipo elegido (los campos son de ese tipo).
#   sort     newest (por omisión) · oldest · price_asc · price_desc
class UnitSales::Search
  SORTS = {
    'newest' => { listed_on: :desc, id: :desc },
    'oldest' => { listed_on: :asc, id: :asc },
    'price_asc' => Arel.sql('price ASC NULLS LAST, id DESC'),
    'price_desc' => Arel.sql('price DESC NULLS LAST, id DESC')
  }.freeze
  NUMERIC = '^-?[0-9]+(\.[0-9]+)?$'

  def initialize(account, params = {})
    @account = account
    @params = params.to_h.with_indifferent_access
  end

  def type
    return @type if defined?(@type)

    @type = @params[:unit_type_id].present? ? UnitType.find_by(account_id: @account.id, id: @params[:unit_type_id]) : nil
  end

  def relation
    scope = InventoryUnit.where(account_id: @account.id)
    scope = scope.where(unit_type_id: type.id) if type
    scope = scope.where(status: statuses) if statuses.any?
    scope = by_text(scope)
    scope = by_price(scope)
    scope = by_fields(scope) if type
    scope.order(SORTS[@params[:sort]] || SORTS['newest'])
  end

  private

  def statuses = Array(@params[:status]).flat_map { |s| s.to_s.split(',') }.select { |s| InventoryUnit.statuses.key?(s) }

  def by_text(scope)
    q = @params[:q].to_s.squish
    return scope if q.blank?

    like = "%#{ActiveRecord::Base.sanitize_sql_like(q)}%"
    scope.where('inventory_units.title ILIKE :q OR inventory_units.code ILIKE :q OR inventory_units.location ILIKE :q', q: like)
  end

  def by_price(scope)
    range = @params[:price].to_h.with_indifferent_access
    scope = scope.where(price: number(range[:min])..) if number(range[:min])
    scope = scope.where(price: ..number(range[:max])) if number(range[:max])
    scope
  end

  def by_fields(scope)
    @params[:fields].to_h.each do |key, filter|
      field = type.field(key)
      next unless field

      filter = filter.to_h.with_indifferent_access
      scope = field['type'] == 'number' ? by_number(scope, field['key'], filter) : by_word(scope, field['key'], filter)
    end
    scope
  end

  # La llave sale de los campos del tipo (no de lo que manda el usuario), así que va segura al SQL.
  def by_number(scope, key, filter)
    value = "CASE WHEN (inventory_units.values ->> '#{key}') ~ :re THEN (inventory_units.values ->> '#{key}')::numeric END"
    scope = scope.where("#{value} >= :n", re: NUMERIC, n: number(filter[:min])) if number(filter[:min])
    scope = scope.where("#{value} <= :n", re: NUMERIC, n: number(filter[:max])) if number(filter[:max])
    scope
  end

  def by_word(scope, key, filter)
    word = filter[:has].to_s.squish
    return scope if word.blank?

    word = ActiveRecord::Base.sanitize_sql_like(I18n.transliterate(word).downcase)
    scope.where("#{plain("inventory_units.values ->> '#{key}'")} LIKE ?", "%#{word}%")
  end

  # Sin acentos ni mayúsculas (la base no tiene unaccent).
  def plain(sql) = "translate(lower(#{sql}), 'áéíóúüñ', 'aeiouun')"

  def number(value) = value.present? ? UnitSales::Values.number(value.to_s) : nil
end
