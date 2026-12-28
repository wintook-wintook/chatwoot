# frozen_string_literal: true

# «Atención a prospectos» — recomendar (los agentes de venta líderes proponen opciones concretas): con lo que
# busca y su presupuesto, 2 o 3 productos del Catálogo, con su precio tal cual y su foto (si la tiene).
# Solo si la empresa eligió «mis precios están en el Catálogo» (Functions::Prospects#skills).
#
#   memoria: state['recomendados'] = [ids]  (no se le recomienda dos veces lo mismo)
#   skills.recommend (Plan-Venta-Unidades U2, sin contestar como siempre): 'count' (cuántas, 3), 'price' (always | asked |
#   advisor), 'photos' (cover | ask | none) y 'no_match' (similar | advisor): si no hay lo que busca, lo más parecido (sin el
#   presupuesto y con menos palabras) o lo pasa a un asesor (2026-12-08; antes solo lo usaba el Inventario de unidades).
#   2026-12-24: 'no_match' también similar_ask y ask. Si la empresa ELIGIÓ cuántas ('count', hasta 20), van por páginas como el
#   Inventario: dice cuántas quedan, «ver más» y la lista completa (Motor2::Skills::RecommendPages). Sin elegir, como siempre.
class Motor2::Skills::Recommend < Motor2::Skills::Base
  include Motor2::Skills::OfferList
  include Motor2::Skills::RecommendPages
  MAX = 3
  BUDGET_SLACK = 1.1 # hasta 10 % arriba de su presupuesto

  def self.key = 'recommend'

  def tools
    return [paged_tool] if paged?

    [fn('recomendar', 'Busca en el Catálogo 2 o 3 opciones que le sirvan, con lo que busca y su presupuesto (si lo dijo). ' \
                      'Las fotos se mandan solas.',
        { lo_que_busca: STR, presupuesto: { type: 'number', description: 'Su presupuesto, si lo dijo (solo el número)' } },
        %w[lo_que_busca])]
  end

  def instructions
    <<~TEXT.strip
      - RECOMENDAR: en cuanto sepas qué busca (y su presupuesto, si lo dijo), usa recomendar y propónle #{how_many} opciones: el
        nombre#{price_rule} de cada una tal cual vienen, y en una línea por qué le sirve. Solo lo que regrese recomendar;
        si no regresa nada, no inventes opciones. Después sigue con la pregunta pendiente.#{paged_rule}
    TEXT
  end

  def call(_name, args)
    wanted = args['lo_que_busca'].to_s
    return paged_call(wanted, args) if paged?

    items = options(wanted, args['presupuesto'].to_f)
    return offer(items) if items.any?
    return { opciones: [], nota: setting(:no_match) == 'ask' ? ASK_NOTE : ADVISOR_NOTE } if %w[ask advisor].include?(setting(:no_match))

    similar = similar_options(wanted)
    return { opciones: [], nota: NOTHING_NOTE } if similar.empty?

    offer(similar).merge(nota: similar_note)
  end

  def similar_note
    ask = ', y termina preguntando si alguna le sirve o si busca algo distinto' if setting(:no_match) == 'similar_ask'
    "No hay exacto lo que pidió: dile claro y natural que no lo tienes y que estas son lo más parecido#{ask}."
  end

  ASK_NOTE = 'No hay en el Catálogo lo que busca: díselo claro y natural («Por ahora no tenemos …»), no ofrezcas otra cosa ni ' \
             'inventes, y pregúntale si le sirve algo distinto.'

  ADVISOR_NOTE = 'No hay en el Catálogo lo que busca: no inventes; dile que un asesor le busca opciones y pásalo con pasar_a_humano.'
  NOTHING_NOTE = 'No hay en el Catálogo nada parecido: no inventes; pregúntale si le sirve algo distinto y sigue con la plática.'

  private

  def offer(items)
    remember(items)
    rows = items.map { |item| row(item) }
    @turn.seen << rows.to_json # sus precios cuentan como vistos (Motor2::Runner#unsourced?)
    @turn.evidence << "Catálogo (recomendar): #{rows.to_json}" # y como confirmados (Motor2::AreaChecks#ensure_evidence)
    { opciones: rows }
  end

  # Lo más parecido: sin presupuesto y, si tampoco, con la palabra más larga de lo que pidió.
  def similar_options(wanted)
    items = options(wanted, 0)
    return items if items.any?

    word = wanted.split(/\s+/).max_by(&:length).to_s
    word.length >= 4 ? options(word, 0) : []
  end

  # Por palabras (Motor2::CatalogSearch) y, si dijo presupuesto, que le alcance; sin repetir lo ya recomendado.
  def options(wanted, budget)
    names = Array(Motor2::CatalogSearch.new(config.account).call(wanted)[:results]).pluck(:nombre)
    scope = config.account.catalog_items.active.where(name: names).where.not(id: Array(state['recomendados']))
    scope = scope.where(price: 1..(budget * BUDGET_SLACK)) if budget.positive?
    scope.with_attached_image.order(price: :desc).limit(max).to_a
  end

  def max = setting(:count).to_i.positive? ? setting(:count).to_i.clamp(1, MAX_COUNT) : MAX

  def how_many = setting(:count).to_i.positive? ? max.to_s : '2 o 3'

  def price_rule
    case setting(:price)
    when 'advisor' then ' (sin precio: los precios los da un asesor)'
    when 'asked' then ' (y su precio solo si lo pregunta)'
    else ' y el precio'
    end
  end

  # No se repiten y sus fotos van con el mensaje.
  def remember(items)
    state['recomendados'] = (Array(state['recomendados']) + items.map(&:id)).uniq.last(30)
    if setting(:photos).to_s.presence_in(%w[ask none]).nil?
      items.each { |item| @turn.attach_blob("catalogo-#{item.id}", item.name, item.image.blob) if item.image.attached? }
    end
    trace.event(:recomendo, items.map(&:name).join(' · '))
  end

  def row(item)
    show_price = setting(:price) != 'advisor'
    { nombre: item.name, precio: (item.price.to_f if show_price), moneda: (item.currency if show_price),
      descripcion: item.description.to_s.truncate(200),
      foto: item.image.attached? }.compact
  end
end
