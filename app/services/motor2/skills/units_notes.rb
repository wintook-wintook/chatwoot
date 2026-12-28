# frozen_string_literal: true

# «Atención a prospectos» › Inventario de unidades (Motor2::Skills::Units) — 2026-12-15 (reporte de Seminuevos Valera;
# sirve para cualquier inventario): la nota del turno con el rango completo de precio, «todo el inventario» y el
# catálogo o fotos en general (lo que lee del mensaje: Motor2::Skills::UnitsAsk), y la lista corta de «todo».
module Motor2::Skills::UnitsNotes
  # 2026-12-15: el rango completo («entre 100 y 200 mil»: antes solo el tope), «todo el inventario» y el catálogo.
  def turn_note
    [more_note, catalog_note, all_note, price_note].compact.join("\n")
  end

  def more_note
    'Quiere ver las que siguen: usa ver_mas_unidades y dáselas en este mensaje.' if wants_more?(@last_reply, @customer_text)
  end

  def price_note
    low, high = Motor2::Skills::UnitsAsk.price_range(@customer_text)
    return nil unless low || high

    limits = [("precio_min #{low.to_i}" if low), ("precio_max #{high.to_i}" if high)].compact.join(' y ')
    "El cliente dijo un monto: antes de calificarlo o pasarlo, usa buscar_unidades con #{limits} y dale en este mensaje " \
      'las que hay (o lo más parecido). Sin el color que pidió antes, si no lo repite en este mensaje.'
  end

  def all_note
    return nil unless Motor2::Skills::UnitsAsk.wants_all?(@customer_text)

    'Pidió ver TODO: usa buscar_unidades con todas: true (aunque ya le hayas dado algunas) y dale la lista como diga el resultado.'
  end

  # Fotos o catálogo en general: lo que la empresa dejó en sus respuestas (p. ej. la liga del catálogo de WhatsApp) va primero.
  def catalog_note
    return nil unless config.skill_on?(:knowledge) && Motor2::Skills::UnitsAsk.catalog?(@customer_text)

    'Si pide el catálogo o fotos EN GENERAL (no de una que ya le ofreciste): PRIMERO usa buscar_en_fuentes con «catálogo ' \
      'fotos» y, si hay una respuesta de la empresa con la liga o el catálogo, mándala tal cual; después ofrécele opciones.'
  end

  private

  def notes(result, list, left)
    nota = [understood_as(result), any_color, result[:relaxed].empty? ? MATCH_NOTE : similar_note(result)]
    nota << Motor2::Skills::OfferList::LIST_NOTE if list
    nota << Motor2::Skills::OfferList::LEFT_NOTE if left.positive?
    { nota: nota.compact.join(' ') }
  end

  def any_color = (ANY_COLOR if state['unidades_busqueda'].to_h['todo_color'])

  ANY_COLOR = 'Se buscó en TODOS los colores (en este mensaje no pidió color): dale todas las que regresan, del color que sean, y ' \
              'no digas que son del color de antes.'
  MATCH_NOTE = 'Estas cumplen lo que pidió: dáselas; no digas que no hay.'
  # Con todas las letras y natural: «No tenemos pickups exactas» (2026-12-24) sonaba raro y no se entendía si había o no.
  SAY_NONE = 'Dilo primero, claro y natural, con el nombre de lo que pidió («Por ahora no tenemos …»); nunca «no tenemos … exactos»'

  def similar_note(result)
    ask = ', y termina preguntando si alguna le sirve o si busca algo distinto' if setting(:no_match) == 'similar_ask'
    "No hay lo que pidió (#{result[:relaxed].join('; ')}). #{SAY_NONE}, y que estas son lo más parecido#{ask}."
  end

  # Una falta de dedo que el código entendió («picups» → «pick up»): que el modelo no diga que no hay.
  def understood_as(result)
    result[:corrected].to_h.map { |said, meant| "«#{said}» se buscó como «#{meant}»." }.join(' ').presence
  end

  ALL_GIVEN = 'Ya le diste todas las que hay con eso: pregúntale si busca algo distinto.'

  def no_match(result)
    if seen_ids(state['unidades_busqueda']).any?
      return { unidades: [], nota: [ALL_GIVEN, ('Eran de todos los colores.' if any_color)].compact.join(' ') }
    end

    nota = if setting(:no_match) == 'advisor'
             'No hay unidades con eso: no inventes; dile que un asesor le busca opciones y pásalo con pasar_a_humano.'
           else
             "No hay unidades disponibles con eso. #{SAY_NONE}; no ofrezcas otras ni inventes: pregúntale si le sirve algo distinto " \
               '(otro tipo, año o precio). Si lo que buscaste no era una marca, modelo, color o tipo sino cómo lo quiere ' \
               '(«económico», «para la familia»), busca otra vez sin esas palabras.'
           end
    { unidades: [], total: result[:total], nota: nota, no_hay: result[:unknown].presence }.compact
  end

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
end
