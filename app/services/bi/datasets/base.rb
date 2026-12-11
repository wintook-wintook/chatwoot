# frozen_string_literal: true

# Tablero de control — lo común de los conjuntos de datos. Cada conjunto calcula sus métricas con los servicios que ya
# existen y con los permisos de quien pregunta (Bi::Context):
#
#   measure(metric, range, filters)          → { value:, by_currency: { 'MXN' => … } | nil }
#   breakdown(metric, dim, range, filters)   → [{ label:, value:, currency:, id: }]   (el desglose por un corte)
#   rows(metric, filters)                    → [{ label:, detail:, value:, currency:, path: }]  (la lista del «quién»)
#   goal(metric, range, filters)             → la meta que trae el negocio (p. ej. el presupuesto) o nil
#
# Las de foto (stock) no usan el rango: son de ahora. Nunca se suman monedas distintas: el valor principal es el de la
# moneda principal de la cuenta y las demás van en by_currency.
class Bi::Datasets::Base
  LIST_LIMIT = 50

  attr_reader :ctx

  def initialize(ctx)
    @ctx = ctx
    @account = ctx.account
  end

  def breakdown(_metric, _dim, _range, _filters) = []

  def rows(_metric, _filters) = []

  def goal(_metric, _range, _filters) = nil

  private

  def base_path = "/app/accounts/#{@account.id}"

  def number(value) = { value: value&.to_f&.round(2), by_currency: nil }

  # { 'MXN' => 10, 'USD' => 2 } → el valor de la moneda principal y todas.
  def money(by_currency)
    list = by_currency.to_h.transform_keys { |c| c.to_s.upcase }.transform_values { |v| v.to_f.round(2) }
    main = ctx.main_currency
    value = list.key?(main) || list.empty? ? list.fetch(main, 0.0) : list.values.first
    currency = list.key?(main) || list.empty? ? main : list.keys.first
    { value: value, by_currency: list, currency: currency }
  end

  def percent(part, total) = total.to_f.positive? ? (part.to_f * 100 / total).round(1) : nil

  def user_names(ids) = @account.users.where(id: ids.compact).pluck(:id, :name).to_h

  def by_user(counts, currency: nil)
    names = user_names(counts.keys)
    counts.map { |id, value| { id: id, label: names[id] || I18n.t('bi.no_seller'), value: value.to_f.round(2), currency: currency } }
          .sort_by { |row| -row[:value] }
  end

  def seller_ids(filters, area = :sales) = ctx.user_ids(area, filters.to_h['seller_id'])
end
