# frozen_string_literal: true

# Tablero de control — el porqué antes de actuar (BI1: sin IA; el diagnóstico con Dali es BI3). Con los mismos datos:
# cuánto cambió contra el periodo anterior, quién pesa más en el desglose y cuántos hay en la lista del «quién».
#   Bi::Controls::Diagnosis.new(ctx, indicator, result, evaluation).text
class Bi::Controls::Diagnosis
  TOP = 3

  def initialize(ctx, indicator, result, evaluation)
    @ctx = ctx
    @indicator = indicator
    @result = result.to_h.deep_stringify_keys
    @evaluation = evaluation.to_h.stringify_keys
    @metric = indicator.metric
  end

  def text
    [@evaluation['reason'], change_line, top_line, list_line].compact.join(' ')
  end

  def top_rows
    @top_rows ||= begin
      dim = @metric.dims.first
      dim ? Bi::Query.new(@ctx, @indicator.spec.merge('dimension' => dim)).run['breakdown'].to_a.first(TOP) : []
    end
  end

  private

  def change_line
    change = @result.dig('compare', 'change_pct')
    return nil if change.nil?

    I18n.t('bi.diagnosis.change', pct: change.to_f.round, sign: change.to_f >= 0 ? '+' : '−')
  end

  def top_line
    rows = top_rows.reject { |r| r['value'].to_f.zero? }
    return nil if rows.empty?

    names = rows.map { |r| "#{r['label']} (#{Bi::Format.value(r['value'], @metric, r['currency'])})" }.join(', ')
    I18n.t('bi.diagnosis.top', names: names)
  end

  def list_line
    return nil unless @metric.list?

    I18n.t('bi.diagnosis.list', n: @result['value'].to_i, name: @metric.name.downcase)
  end
end
