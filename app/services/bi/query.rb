# frozen_string_literal: true

# Tablero de control — LA consulta (Plan-Informes-BI BI0). Un pedido estructurado (lo que guarda un indicador o lo que
# arma Dali a partir de la pregunta) → el número, con su comparativo, desglose, lista, tendencia y «¿cómo se calculó?».
# Nunca SQL libre: la métrica es del catálogo (Bi::Catalog) y la calcula su conjunto con los permisos de quien pregunta.
#
#   Bi::Query.new(ctx, 'metric' => 'sales.won_amount', 'period' => 'this_month', 'compare' => 'previous',
#                      'filters' => { 'seller_id' => 3 }, 'dimension' => 'seller').run(series: true, rows: true)
#
# Las de foto (stock) son de ahora; su comparativo y su tendencia salen de las fotos diarias (bi_snapshots), y no se
# usan para quien ve «solo lo suyo» (las fotos son de toda la empresa).
class Bi::Query
  class Unknown < StandardError; end
  class Denied < StandardError; end

  CACHE_FOR = 10.minutes
  SERIES_POINTS = 12

  attr_reader :metric

  def initialize(ctx, spec, fresh: false)
    @ctx = ctx
    @fresh = fresh
    @spec = spec.to_h.deep_stringify_keys
    @metric = Bi::Catalog.find(@spec['metric'])
    raise Unknown, I18n.t('bi.errors.unknown', key: @spec['metric']) unless @metric
    raise Denied, I18n.t('bi.errors.denied', name: @metric.name) unless @metric.available?(ctx)
  end

  # En Redis unos minutos por pedido + usuario (el tablero, Dali y el detalle piden lo mismo); fresh: true (el botón
  # «Actualizar») lo vuelve a calcular. En pruebas no se guarda.
  def run(series: false, rows: false, top: 10)
    return compute(series, rows, top) if Rails.env.test?

    key = ['bi', @ctx.cache_key, @ctx.today, Digest::SHA1.hexdigest([@spec, series, rows, top].to_json)].join(':')
    cached = !@fresh && Redis::Alfred.get(key)
    return JSON.parse(cached) if cached.present?

    compute(series, rows, top).tap { |result| Redis::Alfred.setex(key, result.to_json, CACHE_FOR.to_i) }
  end

  def period = Bi::Period.name(@spec['period'])

  def filters = @spec['filters'].to_h.compact_blank

  def range
    @range ||= Bi::Period.range(period, zone: @ctx.zone, from: @spec['from'], to: @spec['to'])
  end

  private

  def dataset = @dataset ||= @metric.dataset_class.new(@ctx)

  def compute(series, rows, top)
    current = measure(range)
    result = base_result(current)
    result[:compare] = compare_block(current) if @spec['compare'].present? || !@spec.key?('compare')
    result[:breakdown] = breakdown(top) if @spec['dimension'].present?
    result[:rows] = dataset.rows(@metric, filters) if rows
    result[:series] = series_points if series
    result.deep_stringify_keys
  end

  def breakdown(top) = dataset.breakdown(@metric, @spec['dimension'], range, filters).first(top)

  def base_result(current)
    { metric: @metric.to_h, period: Bi::Period.label(range).merge(name: period), filters: filters,
      value: current[:value], currency: current[:currency], by_currency: current[:by_currency],
      goal: dataset.goal(@metric, range, filters), how: how, as_of: Time.current.iso8601,
      elapsed_percent: (Sales::Period.elapsed_percent(range) if @metric.flow?) }.compact
  end

  def measure(rng)
    dataset.measure(@metric, @metric.flow? ? Bi::Period.elapsed(rng) : rng, filters) || { value: nil }
  end

  def compare_kind = @spec['compare'].presence || 'previous'

  def compare_block(current)
    before = @metric.flow? ? flow_previous : snapshot_value(@ctx.today - Bi::Period.shift(period, compare_kind))
    return { against: compare_kind, value: nil } if before.nil?

    { against: compare_kind, value: before[:value], period: before[:period],
      change_pct: change(current[:value], before[:value]) }
  end

  def flow_previous
    prev = Bi::Period.previous(range, period, compare_kind)
    dataset.measure(@metric, prev, filters).to_h.merge(period: Bi::Period.label(prev))
  end

  def change(now, before)
    return nil if now.nil? || before.nil? || before.to_f.zero?

    ((now.to_f - before.to_f) * 100 / before.to_f.abs).round(1)
  end

  # ── Fotos (stock) ────────────────────────────────────────────────────────────
  def snapshots_allowed? = !@ctx.grant.own?(@metric.area) && filters['seller_id'].blank?

  def snapshot_value(day)
    return nil unless snapshots_allowed?

    snap = @ctx.account.bi_snapshots.where(metric: @metric.key, taken_on: ..day).order(taken_on: :desc).first
    return nil unless snap && snap.taken_on >= day - 3.days

    { value: snap.data['value'], period: { from: snap.taken_on.iso8601, to: snap.taken_on.iso8601 } }
  end

  # ── Tendencia ────────────────────────────────────────────────────────────────
  def series_points
    buckets = Bi::Period.buckets(period, zone: @ctx.zone, count: SERIES_POINTS)
    return stock_series(buckets) unless @metric.flow?

    buckets.map { |b| { from: b.begin.to_date.iso8601, to: b.end.to_date.iso8601, value: measure(b)[:value] } }
  end

  # La última foto de cada periodo; el periodo actual es el valor de ahora.
  def stock_series(buckets)
    snaps = snapshots_since(buckets.first.begin.to_date)
    points = buckets.map { |b| bucket_point(b, snaps.reverse.find { |day, _| day.between?(b.begin.to_date, b.end.to_date) }) }
    points.last[:value] = measure(range)[:value]
    points
  end

  def bucket_point(bucket, snap)
    { from: bucket.begin.to_date.iso8601, to: bucket.end.to_date.iso8601, value: snap&.last&.dig('value') }
  end

  def snapshots_since(day)
    return [] unless snapshots_allowed?

    @ctx.account.bi_snapshots.where(metric: @metric.key, taken_on: day..).order(:taken_on).pluck(:taken_on, :data)
  end

  # ── ¿Cómo se calculó? ────────────────────────────────────────────────────────
  def how
    seller = filters['seller_id'] && @ctx.account.users.where(id: filters['seller_id']).pick(:name)
    { formula: @metric.formula, about: @metric.about, source: @metric.source,
      period: Bi::Period.label(range), scope: scope_text(seller), currency: @metric.money? ? @ctx.main_currency : nil,
      snapshot_note: (@metric.flow? ? nil : I18n.t('bi.how.snapshot')) }
  end

  def scope_text(seller)
    return I18n.t('bi.how.own') if @ctx.grant.own?(@metric.area)
    return I18n.t('bi.how.seller', name: seller) if seller

    I18n.t('bi.how.all')
  end
end
