# frozen_string_literal: true

# «Atención a prospectos» › Inventario de unidades (Motor2::Skills::Units): buscar y dar las opciones por páginas.
# 2026-12-22: la misma búsqueda otra vez con unidades por dar («sí, muéstramelas» y el modelo vuelve a buscar en vez de
# ver_mas_unidades) sigue con las siguientes; antes empezaba de cero y le repetía la misma lista.
module Motor2::Skills::UnitsPaging
  SEARCH_KEYS = %w[lo_que_busca tipo precio_min precio_max rangos orden todas].freeze
  MORE = 'Si pide ver más, usa ver_mas_unidades: da las siguientes sin repetir.'

  private

  def search(args)
    wanted = args.slice(*SEARCH_KEYS).compact
    return page if same_search_left?(wanted)

    state['unidades_busqueda'] = { 'args' => wanted, 'shown' => 0 }
    page
  end

  def more
    return { unidades: [], nota: 'No hay una búsqueda anterior: pregúntale qué busca.' } unless state['unidades_busqueda']

    page
  end

  # La página que sigue de la última búsqueda.
  def page
    saved = state['unidades_busqueda']
    result = run(saved['args'], saved['shown'].to_i)
    return no_match(result) if result[:units].empty?

    shown = saved['shown'].to_i + result[:units].size
    state['unidades_busqueda'] = saved.merge('shown' => shown, 'total' => result[:total])
    page_result(saved, result, [result[:total] - shown, 0].max)
  end

  def page_result(saved, result, left)
    rows = { unidades: shown_rows(saved, result[:units]), total: result[:total], quedan: left }.merge(notes(result))
    left.positive? ? rows.merge(siguientes: MORE) : rows
  end

  def same_search_left?(wanted)
    saved = state['unidades_busqueda'].to_h
    shown = saved['shown'].to_i
    saved['args'] == wanted.deep_stringify_keys && shown.positive? && shown < saved['total'].to_i
  end
end
