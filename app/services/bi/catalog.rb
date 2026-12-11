# frozen_string_literal: true

# Tablero de control — el catálogo de métricas (la «capa semántica», Plan-Informes-BI BI0). Las métricas viven en
# config/kontrolya/bi_metrics.yml y cada una la calcula su conjunto (app/services/bi/datasets/), que llama a los
# servicios de los informes. Dali nunca escribe SQL: escoge una de aquí.
#
#   Bi::Catalog.find('sales.won_amount')
#   Bi::Catalog.available(ctx)            las que existen para esta cuenta y este usuario
#   Bi::Catalog.search('cuánto vendimos', ctx)  las más parecidas (por nombre y sinónimos)
module Bi::Catalog
  FILE = Rails.root.join('config/kontrolya/bi_metrics.yml')
  GROUPS = %w[sales collections attention operation clients money ai].freeze
  STOP = %w[este esta estos estas cuanto cuantos cuantas como vamos tengo tenemos mucho mismo desde hasta para].freeze

  module_function

  def all
    @all ||= YAML.safe_load(FILE.read).map { |key, attrs| Bi::Metric.new(key, attrs) }.freeze
  end

  def find(key) = all.find { |metric| metric.key == key.to_s }

  def available(ctx) = all.select { |metric| metric.available?(ctx) }

  def search(text, ctx, limit: 5)
    words = words(text)
    return [] if words.empty?

    scored = available(ctx).map { |metric| [metric, score(metric, words)] }.select { |_, s| s.positive? }
    scored.sort_by { |_, s| -s }.first(limit).map(&:first)
  end

  # Lo que vive en el sistema administrativo y Kontrolya no trae todavía (caso C de «Lo que pediste y no hay», BI2).
  ADMIN_SYSTEM = /\b(?:(?:compras?|compramos|proveedor(?:es)?|inventarios?|existencias?|almacen(?:es)?|cuentas por pagar|gastos?|
                       nomina|flujo de efectivo|bancos?)\b|contab|factur)/ix

  def admin_system?(text) = I18n.transliterate(text.to_s.downcase).match?(ADMIN_SYSTEM)

  def words(text) = normalize(text).split.reject { |w| w.length < 4 || STOP.include?(w) }

  def score(metric, words)
    texts = ([metric.name] + metric.synonyms).map { |t| normalize(t) }
    words.sum { |w| texts.count { |t| t.include?(w[0, 6]) } } + (texts.include?(words.join(' ')) ? 5 : 0)
  end

  def normalize(text) = I18n.transliterate(text.to_s.downcase).gsub(/[^a-z0-9 ]/, ' ').squish
end
