# frozen_string_literal: true

# Versiones de Kontrolya (2026-12-16): config/academy/versiones.yml. La versión es la fecha de la entrega (AAAA.MM.DD).
#   Academy::Versions.all      → de la más nueva a la más vieja
#   Academy::Versions.current  → la más nueva (la que tiene este servidor)
#   Academy::Versions.find(v)
#   Academy::Versions.problems → lo que está mal (rake academy:check), también los `news:` de la capacitación
module Academy::Versions
  FILE = Rails.root.join('config/academy/versiones.yml')
  FORMAT = /\A\d{4}\.\d{2}\.\d{2}(\.\d+)?\z/
  KINDS = %w[new changed].freeze

  Version = Struct.new(:version, :date, :summary, :corrections, keyword_init: true)

  module_function

  def all
    return load_versions if Rails.env.development?

    @all ||= load_versions
  end

  def current = all.first

  def find(version) = all.find { |v| v.version == version.to_s }

  def load_versions
    YAML.safe_load(File.read(FILE), permitted_classes: [Date]).fetch('versions').map do |raw|
      Version.new(version: raw['version'].to_s, date: raw['date'].to_date, summary: raw['summary'].to_s,
                  corrections: Array(raw['corrections']).map(&:to_s))
    end
  end

  def problems
    keys = all.map(&:version)
    list = keys.grep_v(FORMAT).map { |v| "versión #{v}: debe ser AAAA.MM.DD" }
    list << 'versiones repetidas' if keys.uniq.size != keys.size
    list << 'las versiones van de la más nueva a la más vieja' if keys != keys.sort.reverse
    list + news_problems
  end

  def news_problems
    Academy::Catalog.modules.flat_map do |mod|
      mod.steps.filter_map { |step| step.news && news_problem("#{mod.key}/#{step.key}", step.news) }
    end
  end

  def news_problem(where, news)
    return "#{where}: news.version #{news['version']} no está en versiones.yml" unless find(news['version'])
    return "#{where}: news.kind debe ser #{KINDS.join(', ')}" if KINDS.exclude?(news['kind'])

    "#{where}: news.text vacío" if news['text'].blank?
  end
end
