# frozen_string_literal: true

# «Atención a prospectos» › Recomendar del Catálogo por páginas (2026-12-24): solo cuando la empresa eligió cuántas opciones
# dar. Igual que el Inventario de unidades: hasta 20, dice cuántas quedan, «ver más» da las siguientes sin repetir y una lista
# larga la escribe el código (Motor2::Skills::OfferList). Lo incluye Motor2::Skills::Recommend.
module Motor2::Skills::RecommendPages
  MAX_SEEN = 300

  def prepare(history)
    @last_reply = Array(history).reverse.find { |m| m[:role].to_s == 'assistant' }&.dig(:content).to_s
    @customer_text = Array(history).reverse.find { |m| m[:role].to_s == 'user' }&.dig(:content).to_s
  end

  def turn_note
    return '' unless paged? && wants_more?(@last_reply, @customer_text)

    'Quiere ver las que siguen: usa recomendar otra vez con lo mismo que buscaste y dáselas en este mensaje.'
  end

  private

  def paged? = setting(:count).to_i.positive?

  def paged_tool
    fn('recomendar', "Busca en el Catálogo lo que le sirva (hasta #{max} a la vez), con lo que busca y su presupuesto (si lo dijo). Si " \
                     'pide ver más, llámala otra vez con lo mismo: da las siguientes. Las fotos se mandan solas.',
       { lo_que_busca: { type: 'string', description: 'El producto o servicio, con sus palabras; vacío si pide todo' },
         presupuesto: { type: 'number', description: 'Su presupuesto, si lo dijo (solo el número)' },
         todas: { type: 'boolean', description: 'true si pide ver TODO lo que venden' } }, %w[lo_que_busca])
  end

  def paged_rule = paged? ? " Cuando el resultado diga que uses #{Motor2::Skills::OfferList::MARK}, no escribas tú la lista." : ''

  def paged_call(wanted, args)
    scope = paged_scope(wanted, args)
    fresh = scope.where.not(id: seen_items)
    return paged_page(fresh) if fresh.exists?
    return { opciones: [], nota: 'Ya le diste todas las que hay con eso: pregúntale si busca algo distinto.' } if scope.exists?

    paged_none(wanted)
  end

  def paged_none(wanted)
    return { opciones: [], nota: self.class::ASK_NOTE } if setting(:no_match) == 'ask'
    return { opciones: [], nota: self.class::ADVISOR_NOTE } if setting(:no_match) == 'advisor'

    similar = paged_similar(wanted)
    similar ? paged_page(similar, exact: false) : { opciones: [], nota: self.class::NOTHING_NOTE }
  end

  # Lo que pidió (o todo lo que venden) y, si dijo presupuesto, que le alcance.
  def paged_scope(wanted, args)
    search = Motor2::CatalogSearch.new(config.account)
    items = search.best(wanted) unless args['todas']
    everything = args['todas'] || (items.empty? && wanted.match?(Motor2::Search::OVERVIEW))
    scope = everything ? config.account.catalog_items.sellable : config.account.catalog_items.active.where(id: items.map(&:id))
    budget = args['presupuesto'].to_f
    budget.positive? ? scope.where(price: 1..(budget * self.class::BUDGET_SLACK)) : scope
  end

  # Sin el presupuesto; nil si tampoco hay.
  def paged_similar(wanted)
    scope = paged_scope(wanted, {}).where.not(id: seen_items)
    scope if scope.exists?
  end

  def paged_page(scope, exact: true)
    items = scope.with_attached_image.order(price: :desc, id: :asc).limit(max).to_a
    total = scope.count
    list = items.size > Motor2::Skills::OfferList::LONG
    open_page(items.map { |i| { id: i.id, title: i.name, line: item_line(i) } }, list: list, left: (total if exact))
    trace.event(:recomendo, items.map(&:name).join(' · '))
    paged_photos(items) unless list
    { opciones: paged_rows(items), quedan: total - items.size, nota: paged_note(exact, list, total > items.size) }.compact
  end

  def paged_note(exact, list, more)
    notes = []
    notes << similar_note unless exact
    notes << self.class::LIST_NOTE if list
    notes << self.class::LEFT_NOTE if more
    notes.join(' ').presence
  end

  def paged_rows(items)
    items.map { |item| row(item) }.tap do |rows|
      @turn.seen << rows.to_json
      @turn.evidence << "Catálogo (recomendar): #{rows.to_json}"
    end
  end

  def paged_photos(items)
    return unless setting(:photos).to_s.presence_in(%w[ask none]).nil?

    items.each { |item| @turn.attach_blob("catalogo-#{item.id}", item.name, item.image.blob) if item.image.attached? }
  end

  def item_line(item)
    show = setting(:price) != 'advisor' && item.price.to_f.positive? &&
           (setting(:price) != 'asked' || @turn.last_customer.to_s.match?(Motor2::Skills::UnitsPaging::ASKS_PRICE))
    [list_title(item.name), (list_price(item.price, item.currency) if show)].compact.join(', ')
  end

  def seen_items = Array(state['recomendados'])

  # Lo que sí salió en el mensaje (Motor2::Skills::OfferList#polish).
  def given(ids)
    state['recomendados'] = (seen_items | ids).last(MAX_SEEN)
  end
end
