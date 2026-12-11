# frozen_string_literal: true

# Plan-Venta-Unidades U1 — los valores de los campos de una unidad, según su tipo: solo los campos del tipo; los de
# número como número («150,000» → 150000, «45.5» → 45.5) para poder buscar por rangos; las listas, con la opción tal
# cual la escribió el tipo («automatica» → «Automática»); lo vacío no se guarda.
module UnitSales::Values
  module_function

  def normalize(unit_type, raw)
    raw = raw.to_h.stringify_keys
    unit_type.fields.each_with_object({}) do |row, result|
      value = cast(row, raw[row['key']])
      result[row['key']] = value unless value.nil?
    end
  end

  def cast(row, value)
    text = value.to_s.squish
    return if text.blank?

    case row['type']
    when 'number' then number(text)
    when 'list' then option(row, text)
    else text.first(200)
    end
  end

  # nil si no es número (no se guarda basura en un campo de número).
  def number(text)
    clean = text.delete(' $,')
    return unless clean.match?(/\A-?\d+(\.\d+)?\z/)

    value = clean.to_d
    value == value.truncate ? value.to_i : value.to_f
  end

  def option(row, text)
    key = I18n.transliterate(text).downcase
    row['options'].to_a.find { |option| I18n.transliterate(option).downcase == key } || text.first(60)
  end
end
