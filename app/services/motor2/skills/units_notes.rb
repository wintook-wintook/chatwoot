# frozen_string_literal: true

# «Atención a prospectos» › Inventario de unidades (Motor2::Skills::Units) — 2026-12-15 (reporte de Seminuevos Valera;
# sirve para cualquier inventario): la nota del turno con el rango completo de precio, «todo el inventario» y el
# catálogo o fotos en general (lo que lee del mensaje: Motor2::Skills::UnitsAsk), y la lista corta de «todo».
module Motor2::Skills::UnitsNotes
  # 2026-12-15: el rango completo («entre 100 y 200 mil»: antes solo el tope), «todo el inventario» y el catálogo.
  def turn_note
    [catalog_note, all_note, price_note].compact.join("\n")
  end

  def price_note
    low, high = Motor2::Skills::UnitsAsk.price_range(@customer_text)
    return nil unless low || high

    limits = [("precio_min #{low.to_i}" if low), ("precio_max #{high.to_i}" if high)].compact.join(' y ')
    "El cliente dijo un monto: antes de calificarlo o pasarlo, usa buscar_unidades con #{limits} y dale en este mensaje " \
      'las que hay (o lo más parecido).'
  end

  def all_note
    return nil unless Motor2::Skills::UnitsAsk.wants_all?(@customer_text)

    'Pidió ver TODO: usa buscar_unidades con todas: true y escribe TODAS las que regrese, sin omitir ninguna (un renglón ' \
      'corto por unidad: título y precio); si quedan más, dile cuántas.'
  end

  # Fotos o catálogo en general: lo que la empresa dejó en sus respuestas (p. ej. la liga del catálogo de WhatsApp) va primero.
  def catalog_note
    return nil unless config.skill_on?(:knowledge) && Motor2::Skills::UnitsAsk.catalog?(@customer_text)

    'Si pide el catálogo o fotos EN GENERAL (no de una que ya le ofreciste): PRIMERO usa buscar_en_fuentes con «catálogo ' \
      'fotos» y, si hay una respuesta de la empresa con la liga o el catálogo, mándala tal cual; después ofrécele opciones.'
  end

  private

  # 2026-12-22: ver_unidad solo de una que el cliente nombró o señaló en su mensaje («la primera», «el jetta», «fotos de
  # esa»); preguntaba por el financiamiento y el agente le sacaba una unidad que solo le había ofrecido.
  POINTED = /\b(es[eao]s?|est[eao]s?|aquel(la)?|detalles?|fotos?|ficha|n[uú]mero|\d+)\b/i
  # «La primera» señala una unidad solo si lo último que le dijo fue una lista de unidades (no la de financiamientos).
  ORDINAL = /\b(primer[oa]?|segund[oa]|tercer[oa]?|cuart[oa]|quint[oa]|[uú]ltim[oa])\b/i
  UNREQUESTED = 'El cliente no pidió esa unidad en su mensaje: no la saques ni digas que le interesa; contesta lo que preguntó.'

  # Ni la señala ahora ni la nombró antes por lo que la distingue de las otras que le ofreciste (no el color de todas).
  def unrequested?(unit)
    return false if @customer_text.blank? || pointed? || Array(state['unidades']).size < 2

    said = plain(@customer_said).split
    !own_words(unit).intersect?(said)
  end

  # Lo que la distingue de las otras que le ofreció (marca, modelo, año; no el color que comparten).
  def own_words(unit)
    others = Array(state['unidades']).reject { |o| o['id'] == unit.id }.flat_map { |o| plain(o['titulo']).split }
    plain(unit.title).split.select { |w| w.size >= 3 } - others
  end

  def pointed?
    text = plain(@customer_text)
    text.match?(POINTED) || (text.match?(ORDINAL) && listed_units_last?)
  end

  def listed_units_last?
    reply = plain(@last_reply)
    reply.blank? || Array(state['unidades']).any? { |o| reply.include?(plain(o['titulo'])) }
  end

  def plain(text) = UnitSales::AgentSearch.plain(text)

  # «Todo el inventario»: renglones cortos y sin fotos (20 portadas serían demasiado).
  def list(units)
    remember(units)
    trace.event(:unidades, units.map(&:title).join(' · '))
    units.map { |unit| { numero: number_of(unit), titulo: unit.title, precio: price(unit), moneda: (unit.currency if price(unit)) }.compact }
         .tap { |rows| evidence(rows) }
  end

  def shown_rows(saved, units) = saved.dig('args', 'todas') ? list(units) : offer(units)
end
