# frozen_string_literal: true

# Plan-Venta-Unidades U2 — «Atención a prospectos» › habilidad «Unidades»: busca en el Inventario de unidades (autos,
# lotes, casas…) como un vendedor, con lo que aprendió Seminuevos Valera en el 1.0:
#   - la búsqueda la hace el código, exacta (UnitSales::AgentSearch): solo disponibles, sinónimos, rangos y orden;
#   - si hay unidades que cumplen, nunca «no hay»; si no hay, lo más parecido diciendo qué cambió;
#   - «ver más» da las siguientes sin repetir ni inventar;
#   - recuerda lo que le ofreció («el segundo», «el gris») y avisa si una ya se apartó o vendió;
#   - no inventa datos: lo que no está en la ficha no lo sabe.
# Lo prende la función (Motor2::Functions::Prospects#units_skill) con:
#   skills.units = { 'on' => true, 'type_ids' => [], 'count' => 3, 'price' => 'always|asked|advisor',
#                    'photos' => 'cover|ask|none', 'no_match' => 'similar|advisor' }
#
#   memoria: state['unidades'] = [{ 'id', 'titulo' }]  lo que se le ofreció, numerado (máx. 30)
#            state['unidades_busqueda'] = { 'args' => {…}, 'shown' => n }  la última búsqueda (para «ver más»)
class Motor2::Skills::Units < Motor2::Skills::Base
  include Motor2::Skills::UnitsNotes
  include Motor2::Skills::UnitsPaging

  MAX_OFFERED = 30
  # «Mándame todo el inventario» (2026-12-15): una lista corta de hasta 20 (título y precio), sin fotos.
  LIST_MAX = 20
  MAX_PHOTOS = 3
  SORTS = %w[cheapest priciest newest].freeze

  def self.key = 'units'

  def tools
    [fn('buscar_unidades', "Busca en el inventario (#{type_names}) lo que pide el cliente. Solo regresa disponibles. " \
                           'Las fotos se mandan solas.', search_properties),
     fn('ver_mas_unidades', 'Las siguientes de la última búsqueda, cuando pide ver más («¿qué otras tienes?», «el resto»).'),
     fn('ver_unidad', 'La ficha completa de una que ya le ofreciste (cuando pide detalles o fotos de esa).',
        { numero: { type: 'integer', description: 'Su número en UNIDADES QUE YA LE OFRECISTE' } }, %w[numero])]
  end

  def instructions
    <<~TEXT.strip
      - INVENTARIO (#{type_names}): si pregunta si tienen algo («¿tienen trocas?», «¿cuál es la más barata?») o ya dijo qué
        busca o su presupuesto, usa buscar_unidades ANTES de contestar (aunque falten preguntas por hacer) y dale las opciones
        en ese mismo mensaje; después sigue con la pregunta pendiente. Nunca digas que sí hay algo sin haberlo buscado. Con su
        presupuesto, busca con precio_max antes de calificarlo o pasarlo. En «lo_que_busca» pon solo lo concreto
        (marca, modelo, color, tipo: «troca gris», «kia forte»); los años, precios y medidas van en sus rangos, no en el texto.
        Si no dijo un dato (año, color…), no se lo pidas antes de buscar: busca con lo que dio. Busca con lo que pide AHORA:
        no arrastres el color, año o precio de una búsqueda anterior si no lo repite («¿tienes jetta?» después de pedir
        blancos es «jetta», de cualquier color).
        Propón las que regrese (máximo #{count}), cada una con su título#{price_rule} y en una línea por qué le sirve.
        Si pide TODO el inventario o todas las opciones, busca con todas: true y dale TODAS las que regrese, sin omitir
        ninguna, un renglón por unidad (título#{price_rule}), sin «por qué le sirve»; si quedan más, dile cuántas.
        Si regresa unidades, NUNCA digas que no hay. Si viene «se aflojó», dile primero qué no hay y que estas son lo más
        parecido. Lo que no venga en la ficha (garantía, historial, si acepta cambio…) no lo sabes: no lo inventes.
      - «¿Qué otras tienes?» o «ver más»: ver_mas_unidades (no repitas las que ya le diste). «El segundo», «el gris»: son de
        UNIDADES QUE YA LE OFRECISTE; para detalles o fotos de una, ver_unidad con su número. «La primera», «la otra» son de
        la ÚLTIMA lista que le diste: si fue de otra cosa (opciones de pago, servicios…), habla de esa, no de una unidad.
      - Habla de una unidad solo si el cliente la pidió, la nombró o la escogió: ofrecerla no es que le interese. No se la
        vuelvas a sacar ni digas «la que te interesa» si no lo dijo.
      - Si el cliente manda una foto de una unidad, no supongas cuál es: pregúntale cuál (marca, modelo o clave), salvo que lo escriba.
    TEXT
  end

  # El último mensaje del cliente: si trae un monto («menos de 200 mil»), la nota del turno le pide buscar con ese tope.
  def prepare(history)
    said = history.select { |m| m[:role].to_s == 'user' }.map { |m| m[:content].to_s }
    @customer_text = said.last.to_s
    @customer_said = said.last(8).join(' ')
    @last_reply = history.reverse.find { |m| m[:role].to_s == 'assistant' }&.dig(:content).to_s
  end

  # Lo último que lee el modelo: con un presupuesto en el mensaje, primero las opciones (antes de calificarlo o pasarlo).
  def memory
    offered = Array(state['unidades'])
    return '' if offered.empty?

    available = InventoryUnit.available.where(id: offered.pluck('id')).pluck(:id)
    lines = offered.each_with_index.map do |row, i|
      "#{i + 1}. #{row['titulo']}#{' (YA NO ESTÁ DISPONIBLE: se apartó o se vendió)' unless available.include?(row['id'])}"
    end
    "UNIDADES QUE YA LE OFRECISTE:\n#{lines.join("\n")}"
  end

  def call(name, args)
    case name
    when 'buscar_unidades' then search(args)
    when 'ver_mas_unidades' then more
    when 'ver_unidad' then detail(args['numero'].to_i)
    else super
    end
  end

  private

  def run(args, offset)
    finder.call(words: args['lo_que_busca'].to_s, type: args['tipo'], price: { 'min' => args['precio_min'], 'max' => args['precio_max'] },
                ranges: ranges(args['rangos']), sort: args['orden'].to_s.presence_in(SORTS), offset: offset,
                limit: args['todas'] ? LIST_MAX : count)
  end

  def notes(result)
    return { nota: 'Estas cumplen lo que pidió: dáselas; no digas que no hay.' } if result[:relaxed].empty?

    { nota: "Se aflojó la búsqueda (#{result[:relaxed].join('; ')}): dile que no hay exacto y que estas son lo más parecido." }
  end

  def no_match(result)
    shown = state['unidades_busqueda'].to_h['shown'].to_i
    return { unidades: [], nota: 'Ya le diste todas las que hay con eso: pregúntale si busca algo distinto.' } if shown.positive?

    nota = if setting(:no_match) == 'advisor'
             'No hay unidades con eso: no inventes; dile que un asesor le busca opciones y pásalo con pasar_a_humano.'
           else
             'No hay unidades disponibles con eso: no inventes; pregúntale si le sirve algo distinto (otro tipo, año o precio).'
           end
    { unidades: [], total: result[:total], nota: nota }
  end

  def detail(number)
    row = Array(state['unidades'])[number - 1]
    unit = row && InventoryUnit.find_by(id: row['id'], account_id: config.account.id)
    return { error: "No hay una unidad #{number} en las que le ofreciste." } unless unit
    return { nota: "#{unit.title} ya no está disponible (se apartó o se vendió): ofrécele otras parecidas." } unless unit.available?
    return { nota: UNREQUESTED } if unrequested?(unit)

    photos(unit, MAX_PHOTOS) unless setting(:photos) == 'none'
    data = row_for(unit, full: true)
    evidence(data)
    { unidad: data }
  end

  # Lo que se le ofrece: se numera en la memoria, sus portadas van con el mensaje y sus datos cuentan como vistos.
  def offer(units)
    remember(units)
    units.each { |unit| photos(unit, 1) } if cover_photos?
    trace.event(:unidades, units.map(&:title).join(' · '))
    units.map { |unit| row_for(unit) }.tap { |rows| evidence(rows) }
  end

  def remember(units)
    offered = Array(state['unidades'])
    new_ones = units.reject { |unit| offered.any? { |o| o['id'] == unit.id } }
    state['unidades'] = (offered + new_ones.map { |unit| { 'id' => unit.id, 'titulo' => unit.title } }).last(MAX_OFFERED)
  end

  # Sin contestar, la portada va al ofrecer.
  def cover_photos? = setting(:photos).to_s.presence_in(%w[ask none]).nil?

  def evidence(data)
    @turn.seen << data.to_json # sus precios cuentan como vistos (Motor2::Runner#unsourced?)
    @turn.evidence << "Inventario de unidades: #{data.to_json}"
  end

  def photos(unit, limit)
    list = [unit.cover_photo, *unit.photos.sort_by(&:id)].compact.uniq(&:id).first(limit)
    list.each_with_index { |photo, i| @turn.attach_blob("unidad-#{unit.id}-#{photo.id}", "#{unit.title} (#{i + 1})", photo.blob) }
  end

  def row_for(unit, full: false)
    { numero: number_of(unit), titulo: unit.title, clave: unit.code, precio: price(unit), moneda: (unit.currency if price(unit)),
      datos: details(unit, unit.unit_type, full), ubicacion: unit.location.presence, mapa: unit.map_url.presence,
      descripcion: (unit.description.to_s.truncate(400).presence if full), fotos: unit.photos.attached? || nil }.compact
  end

  def number_of(unit)
    index = Array(state['unidades']).index { |o| o['id'] == unit.id }
    index && (index + 1)
  end

  # Lo que no va en el título: «Kilometraje: 45000 · Transmisión: Automática» (todo, en la ficha).
  def details(unit, type, full)
    fields = type&.fields.to_a.reject { |f| f['title'] && !full }
    list = fields.filter_map { |f| "#{f['label']}: #{unit.value_text(f)}" if unit.value_text(f) }
    (full ? list : list.first(4)).join(' · ').presence
  end

  def price(unit)
    return if setting(:price) == 'advisor' || unit.price.nil?

    unit.price.to_f
  end

  def price_rule
    case setting(:price)
    when 'advisor' then ' (sin precio: los precios los da un asesor)'
    when 'asked' then ' (el precio solo si lo pregunta)'
    else ', su precio tal cual'
    end
  end

  def ranges(raw)
    Array(raw).each_with_object({}) do |row, out|
      row = row.to_h.stringify_keys
      key = field_key(row['campo'])
      out[key] = { 'min' => row['desde'], 'max' => row['hasta'] } if key
    end
  end

  # El campo por su nombre («Año») o su llave («year»).
  def field_key(name)
    plain = UnitSales::AgentSearch.plain(name)
    number_fields.find { |f| [UnitSales::AgentSearch.plain(f['label']), f['key']].include?(plain) }&.dig('key')
  end

  def search_properties
    props = { lo_que_busca: { type: 'string', description: 'Solo lo concreto: marca, modelo, color o tipo («troca gris»)' },
              precio_min: { type: 'number', description: 'El mínimo, si dio un rango («entre 100 y 200 mil» → 100000)' },
              precio_max: { type: 'number', description: 'Su presupuesto o el máximo del rango (solo el número)' },
              todas: { type: 'boolean', description: 'true si pide ver TODO el inventario o todas las opciones' },
              orden: { type: 'string', enum: SORTS, description: 'cheapest = el más barato, priciest = el más caro, newest = el más nuevo' } }
    props[:tipo] = { type: 'string', enum: finder.types.map(&:plural_name) } if finder.types.size > 1
    if number_fields.any?
      props[:rangos] = { type: 'array', description: 'Rangos de número que pidió («del 2020 para arriba», «más de 150 m²»)',
                         items: { type: 'object', properties: { campo: { type: 'string', enum: number_fields.pluck('label').uniq },
                                                                desde: { type: 'number' }, hasta: { type: 'number' } },
                                  required: %w[campo] } }
    end
    props
  end

  def number_fields = @number_fields ||= finder.types.flat_map(&:fields).select { |f| f['type'] == 'number' }.uniq { |f| f['key'] }

  def type_names = finder.types.map(&:plural_name).join(', ').presence || 'unidades'

  def count = setting(:count).to_i.positive? ? setting(:count).to_i.clamp(1, 5) : 3

  def finder = @finder ||= UnitSales::AgentSearch.new(config.account, type_ids: Array(setting(:type_ids)).map(&:to_i).select(&:positive?))
end
