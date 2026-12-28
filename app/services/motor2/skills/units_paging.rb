# frozen_string_literal: true

# «Atención a prospectos» › Inventario de unidades (Motor2::Skills::Units): buscar y dar las opciones por páginas.
# 2026-12-22: la misma búsqueda otra vez con unidades por dar («sí, muéstramelas» y el modelo vuelve a buscar en vez de
# ver_mas_unidades) sigue con las siguientes; antes empezaba de cero y le repetía la misma lista.
# 2026-12-24: lo dado se guarda por unidad y solo si salió en el mensaje (Motor2::Skills::OfferList). Si en el mismo turno
# repite la búsqueda (una revisión le pidió reescribir), regresa la misma página: antes se saltaba 20 sin enseñarlas.
#   memoria: state['unidades_busqueda'] = { 'args' => {…}, 'vistas' => [ids], 'left' => n }
module Motor2::Skills::UnitsPaging
  SEARCH_KEYS = %w[lo_que_busca tipo precio_min precio_max rangos orden todas].freeze
  MORE = 'Si pide ver más, usa ver_mas_unidades: da las siguientes sin repetir.'

  private

  def search(args)
    asked = args.slice(*SEARCH_KEYS).compact.deep_stringify_keys
    wanted = drops_color? ? without_old_color(asked) : asked
    return @found if @found && @wanted == wanted

    @wanted = wanted
    said_budget
    state['unidades_busqueda'] = { 'args' => wanted, 'vistas' => [], 'todo_color' => wanted != asked } unless same_search_left?(wanted)
    page
  end

  # 2026-12-24: «¿alguna entre 150 y 200 mil?» después de pedir blancos es de cualquier color (lo decidió el equipo). El
  # modelo a veces lo arrastraba. Si el agente le acaba de preguntar su presupuesto, sigue siendo lo que ya buscaba.
  def drops_color?
    Motor2::Skills::UnitsAsk.price_range(@customer_text).to_a.any? && !@last_reply.to_s.match?(/presupuesto/i)
  end

  # «entre 150 y 200 mil»: el modelo escribe «$150,000» y ese monto lo dijo el cliente, no lo inventó (Motor2::Runner#unsourced?).
  def said_budget
    limits = Motor2::Skills::UnitsAsk.price_range(@customer_text).to_a.compact
    @turn.seen << limits.map(&:to_i).join(' ') if limits.any?
  end

  def without_old_color(wanted)
    return wanted if wanted['lo_que_busca'].blank?

    said = plain(@customer_text).split.flat_map { |w| UnitSales::Words.either(w.delete_suffix('s')) }
    kept = wanted['lo_que_busca'].split.reject { |w| said.exclude?(plain(w).delete_suffix('s')) && color?(plain(w)) }
    wanted.merge('lo_que_busca' => kept.join(' '))
  end

  # ¿Es un color de su inventario? (el campo «Color» del tipo, si tiene)
  def color?(word)
    keys = finder.types.flat_map(&:fields).select { |f| plain(f['label']).match?(/\bcolor\b/) }.pluck('key').uniq
    keys.any? do |key|
      colors = InventoryUnit.where(account_id: config.account.id).distinct.pluck(Arel.sql(ActiveRecord::Base.sanitize_sql(['values ->> ?', key])))
      colors.flat_map { |c| plain(c).split }.intersect?(UnitSales::Words.either(word.delete_suffix('s')))
    end
  end

  def more
    return { unidades: [], nota: 'No hay una búsqueda anterior: pregúntale qué busca.' } unless state['unidades_busqueda']
    return @found if @found && @wanted == :more

    @wanted = :more
    page
  end

  # La página que sigue de la última búsqueda.
  def page
    saved = state['unidades_busqueda']
    result = run(saved['args'], seen_ids(saved))
    return @found = no_match(result) if result[:units].empty?

    @found = page_result(saved, result, [result[:left] - result[:units].size, 0].max)
  end

  def page_result(saved, result, left)
    units = result[:units]
    list = saved.dig('args', 'todas') || units.size > Motor2::Skills::OfferList::LONG
    open_page(units.map { |u| { id: u.id, title: u.title, line: unit_line(u) } }, list: list, left: (result[:left] if result[:relaxed].empty?))
    rows = { unidades: list ? list(units) : offer(units), total: result[:total], quedan: left }.merge(notes(result, list, left))
    left.positive? ? rows.merge(siguientes: MORE) : rows
  end

  # Lo que ya se le dio de esta búsqueda (las pláticas de antes solo guardaban cuántas: cuentan las que ya se le ofrecieron).
  def seen_ids(saved)
    saved['vistas'] ||= saved['shown'].to_i.positive? ? Array(state['unidades']).pluck('id') : []
  end

  def same_search_left?(wanted)
    saved = state['unidades_busqueda'].to_h
    left = saved['left'] || (saved['total'].to_i - saved['shown'].to_i)
    saved['args'] == wanted && (Array(saved['vistas']).any? || saved['shown'].to_i.positive?) && left.positive?
  end

  # Lo que sí salió en el mensaje (Motor2::Skills::OfferList#polish); lo demás se le vuelve a ofrecer.
  def given(ids)
    saved = state['unidades_busqueda'].to_h
    seen = Array(saved['vistas']) | ids
    state['unidades'] = Array(state['unidades']).reject { |row| Array(@just_offered).include?(row['id']) && ids.exclude?(row['id']) }
    state['unidades_busqueda'] = saved.merge('vistas' => seen, 'left' => finder_left(saved, seen))
    @found = @wanted = @just_offered = nil
  end

  def finder_left(saved, seen) = run(saved['args'], seen)[:left]

  def unit_line(unit) = [list_title(unit.title), (list_price(price(unit), unit.currency) if tell_price?)].compact.join(', ')

  # «El precio solo si lo pregunta»: en la lista va si preguntó por él o dio su presupuesto.
  ASKS_PRICE = /preci|cu[aá]nto|cuest|presupuesto|costo/i

  def tell_price?
    setting(:price) != 'asked' || @customer_text.to_s.match?(ASKS_PRICE) || Motor2::Skills::UnitsAsk.price_range(@customer_text).present?
  end
end
