# frozen_string_literal: true

# «Atención a prospectos» — recomendar (los agentes de venta líderes proponen opciones concretas): con lo que
# busca y su presupuesto, 2 o 3 productos del Catálogo, con su precio tal cual y su foto (si la tiene).
# Solo si la empresa eligió «mis precios están en el Catálogo» (Functions::Prospects#skills).
#
#   memoria: state['recomendados'] = [ids]  (no se le recomienda dos veces lo mismo)
#   skills.recommend (Plan-Venta-Unidades U2, sin contestar como siempre): 'count' (cuántas, 3), 'price' (always | asked |
#   advisor), 'photos' (cover | ask | none) y 'no_match' (similar | advisor): si no hay lo que busca, lo más parecido (sin el
#   presupuesto y con menos palabras) o lo pasa a un asesor (2026-12-08; antes solo lo usaba el Inventario de unidades).
class Motor2::Skills::Recommend < Motor2::Skills::Base
  MAX = 3
  BUDGET_SLACK = 1.1 # hasta 10 % arriba de su presupuesto

  def self.key = 'recommend'

  def tools
    [fn('recomendar', 'Busca en el Catálogo 2 o 3 opciones que le sirvan, con lo que busca y su presupuesto (si lo dijo). ' \
                      'Las fotos se mandan solas.',
        { lo_que_busca: STR, presupuesto: { type: 'number', description: 'Su presupuesto, si lo dijo (solo el número)' } },
        %w[lo_que_busca])]
  end

  def instructions
    <<~TEXT.strip
      - RECOMENDAR: en cuanto sepas qué busca (y su presupuesto, si lo dijo), usa recomendar y propónle #{how_many} opciones: el
        nombre#{price_rule} de cada una tal cual vienen, y en una línea por qué le sirve. Solo lo que regrese recomendar;
        si no regresa nada, no inventes opciones. Después sigue con la pregunta pendiente.
    TEXT
  end

  def call(_name, args)
    wanted = args['lo_que_busca'].to_s
    items = options(wanted, args['presupuesto'].to_f)
    return offer(items) if items.any?
    return { opciones: [], nota: ADVISOR_NOTE } if setting(:no_match) == 'advisor'

    similar = similar_options(wanted)
    return { opciones: [], nota: NOTHING_NOTE } if similar.empty?

    offer(similar).merge(nota: 'No hay exacto lo que pidió: dile que no lo tienes tal cual y que estas son lo más parecido.')
  end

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

  def max = setting(:count).to_i.positive? ? setting(:count).to_i.clamp(1, 5) : MAX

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
