# frozen_string_literal: true

# Tablero de control — la descripción de la tarea que propone un indicador: el diagnóstico y la lista del «quién».
module Bi::Controls::TaskText
  MAX_ROWS = 20

  module_function

  def call(indicator, diagnosis, rows)
    lines = [diagnosis.to_s]
    if rows.present?
      lines << ''
      lines << I18n.t('bi.task.who')
      rows.first(MAX_ROWS).each do |row|
        amount = row['value'] && Bi::Format.value(row['value'], indicator.metric, row['currency'])
        lines << "• #{[row['label'], row['detail'], amount].compact_blank.join(' · ')}"
      end
    end
    lines << ''
    lines << I18n.t('bi.task.from', board: indicator.bi_dashboard.name)
    lines.join("\n").strip
  end
end
