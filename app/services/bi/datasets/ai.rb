# frozen_string_literal: true

# Tablero de control — la IA de Kontrolya (BI0, ai_usage_daily): cuánto se usó y cuánto costó (estimado), por quién
# (Dali, el Constructor, cada agente). Solo el Administrador.
class Bi::Datasets::Ai < Bi::Datasets::Base
  def measure(metric, range, _filters)
    usage = scope(range)
    return money('USD' => usage.sum(:cost_usd)).merge(currency: 'USD', value: usage.sum(:cost_usd).to_f.round(2)) if metric.key == 'ai.cost'

    number(usage.sum(:calls))
  end

  def breakdown(metric, _dim, range, _filters)
    cost = metric.key == 'ai.cost'
    rows = scope(range).group(:source).sum(cost ? :cost_usd : :calls).map do |source, value|
      { label: I18n.t("bi.ai_sources.#{source}", default: source), value: value.to_f.round(2), currency: (cost ? 'USD' : nil) }
    end
    rows.sort_by { |r| -r[:value] }
  end

  private

  def scope(range) = @account.ai_usage_dailies.where(day: range.begin.to_date..range.end.to_date)
end
