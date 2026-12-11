# frozen_string_literal: true

# Tablero de control — el dashboard GENERADO (Plan-Informes-BI: «primero el control, el dashboard se genera solo»).
# Del tablero salen sus indicadores; de cada uno, con los permisos de quien lo abre: su número, su comparativo, su
# tendencia, su color y la gráfica que mejor le queda. Arriba «Lo principal» (los fijados); luego las secciones: las
# propias del tablero en su orden o, si no tiene, una por área (cada una con el peor color de los suyos). areas trae
# el semáforo por área de todos (y sus indicadores, para Excel y Dali). La misma vista sirve en la compu, en el celular y en las tarjetas de Dali.
#
#   chart: number (número + tendencia) · table (lista del «quién») · pair (dos líneas: indicador en pareja)
#   color: green · yellow · red · gray (informativo o sin dato) · learning (aprendiendo: no pinta rojos)
class Bi::Board::Layout
  COLOR_RANK = { 'red' => 3, 'yellow' => 2, 'green' => 1, 'learning' => 0, 'gray' => 0 }.freeze
  LIST_PREVIEW = 5

  def initialize(board, ctx, period: nil, seller_id: nil, fresh: false)
    @board = board
    @ctx = ctx
    @fresh = fresh
    @period = period.presence
    @seller_id = seller_id.presence
  end

  def call
    # Lo que su rol no le deja ver (Cobranza, IA, montos) no sale: ni gris ni «no tienes acceso».
    cards = @board.bi_indicators.map { |indicator| card(indicator) }.reject { |c| c[:denied] }
    { board: Bi::Board::Json.board(@board), filters: { period: @period, seller_id: @seller_id }, areas: areas(cards),
      principal: cards.select { |c| c[:pinned] }, sections: sections(cards.reject { |c| c[:pinned] }), color: worst(cards),
      proposals: proposals, generated_at: Time.current.iso8601 }
  end

  def card(indicator)
    result = Bi::Query.new(@ctx, spec_for(indicator.spec), fresh: @fresh).run(series: true, rows: indicator.metric.list?)
    evaluation = Bi::Controls::Evaluate.new(indicator, result, metric: indicator.metric).call
    base(indicator).merge(result: slim(result, indicator), evaluation: evaluation, color: shown_color(indicator, evaluation),
                          chart: chart(indicator), companion: companion(indicator), doing: doing(indicator))
  rescue Bi::Query::Denied
    { id: indicator.id, denied: true }
  rescue Bi::Query::Unknown => e
    base(indicator).merge(color: 'gray', error: e.message, chart: 'number')
  end

  def spec_for(spec)
    spec = spec.to_h.deep_dup
    spec['period'] = @period if @period && Bi::Catalog.find(spec['metric'])&.flow?
    spec['filters'] = spec['filters'].to_h.merge('seller_id' => @seller_id) if @seller_id
    spec
  end

  private

  def areas(cards)
    groups = cards.group_by { |c| c[:group] }.sort_by { |group, _| Bi::Catalog::GROUPS.index(group) || 99 }
    groups.map do |group, list|
      { key: group, color: worst(list), counts: list.group_by { |c| c[:color] }.transform_values(&:size), indicators: list }
    end
  end

  # Las secciones propias en su orden (lo que no cae en ninguna va al final, en «Otros»), o una por área.
  def sections(cards)
    return areas(cards).map { |a| a.slice(:key, :color, :indicators).merge(area: a[:key], name: nil) } unless @board.custom_sections?

    keys = @board.sections.pluck('key')
    list = @board.sections.map do |section|
      mine = cards.select { |c| c[:section] == section['key'] }
      { key: section['key'], name: section['name'], color: worst(mine), indicators: mine }
    end
    other = cards.reject { |c| keys.include?(c[:section]) }
    list << { key: '_other', name: nil, color: worst(other), indicators: other } if other.any?
    list
  end

  def base(indicator)
    { id: indicator.id, title: indicator.title, metric: indicator.metric&.to_h, group: indicator.metric&.group || indicator.area,
      kind: indicator.kind, pinned: indicator.pinned, section: indicator.section, size: indicator.size,
      state: indicator.learning? ? 'learning' : indicator.state,
      informative: indicator.informative?, control: indicator.control, spec: indicator.spec, position: indicator.position }
  end

  def slim(result, indicator)
    keep = %w[value currency by_currency goal compare period elapsed_percent series how as_of]
    out = result.slice(*keep)
    out['rows'] = Array(result['rows']).first(LIST_PREVIEW) if indicator.metric.list?
    out['rows_total'] = result['value'] if indicator.metric.list?
    out
  end

  # «Aprendiendo»: las primeras semanas no pinta rojos (se ve el color que tendría, en la razón).
  def shown_color(indicator, evaluation)
    return evaluation[:color] unless indicator.learning? && %w[red yellow].include?(evaluation[:color])

    'learning'
  end

  def chart(indicator)
    return 'table' if indicator.metric.list?
    return 'pair' if indicator.companion_spec.present?

    'number'
  end

  def companion(indicator)
    return nil if indicator.companion_spec.blank?

    result = Bi::Query.new(@ctx, spec_for(indicator.companion_spec), fresh: @fresh).run(series: true)
    { metric: Bi::Catalog.find(indicator.companion_spec['metric'])&.to_h, value: result['value'], currency: result['currency'],
      series: result['series'] }
  rescue Bi::Query::Denied, Bi::Query::Unknown
    nil
  end

  # «Qué se está haciendo» en ese indicador: lo último que propuso o hizo (14 días).
  def doing(indicator)
    last = indicator.bi_interventions.where(created_at: 14.days.ago..).order(created_at: :desc).first
    last && Bi::Interventions.as_json(last)
  end

  def proposals
    @board.account.bi_interventions.proposed.joins(:bi_indicator).where(bi_indicators: { bi_dashboard_id: @board.id }).count
  end

  def worst(cards) = cards.pluck(:color).max_by { |color| COLOR_RANK.fetch(color, 0) } || 'gray'
end
