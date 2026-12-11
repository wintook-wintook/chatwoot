# frozen_string_literal: true

# Tablero de control — cómo se lee un número en un texto (avisos, diagnóstico, Excel y Dali): $12,500 MXN, 45%,
# 12 min, 3.5 días.
module Bi::Format
  module_function

  def value(number, metric, currency = nil)
    return I18n.t('bi.no_data') if number.nil?

    case metric.unit
    when 'money' then "$#{ActiveSupport::NumberHelper.number_to_delimited(number.to_f.round(0))} #{currency}".strip
    when 'percent' then "#{number.to_f.round(1).to_s.delete_suffix('.0')}%"
    when 'seconds' then Reports::Typical.text(number)
    when 'days' then I18n.t('bi.days', n: number.to_f.round(1).to_s.delete_suffix('.0'))
    else ActiveSupport::NumberHelper.number_to_delimited(number.to_f.round(1).to_s.delete_suffix('.0'))
    end
  end
end
