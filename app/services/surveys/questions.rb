# frozen_string_literal: true

# Plan-Encuestas — las preguntas de una encuesta, limpias.
#
#   [{ 'key' => 'q1', 'type' => 'nps', 'text' => '¿Qué tan probable es que nos recomiendes?', 'required' => true,
#      'low' => 6, 'options' => [], 'show_if' => { 'key' => 'q1', 'below' => 7 } }]
#
#   type   nps (0–10) · rating (1–5, caritas o estrellas) · ces (1–7, qué tan fácil fue) · yesno · choice (una opción)
#          · open (texto) · staff («¿quién te atendió?»: elige a alguien del equipo; califica a esa persona)
#   low    calificación que ya cuenta como baja (nps ≤ 6, rating ≤ 2, ces ≤ 3 de fábrica; yesno: «no» si low = 'no')
#   show_if  se pregunta solo si la de `key` salió menor a `below` («¿qué falló?» después de una calificación baja) o, desde
#            2026-12-18, si contestó `equals` (un sí/no: 'yes' | 'no', o una de sus opciones)
module Surveys::Questions
  TYPES = %w[nps rating ces yesno choice open staff].freeze
  SCORED = %w[nps rating ces].freeze
  RANGES = { 'nps' => 0..10, 'rating' => 1..5, 'ces' => 1..7 }.freeze
  DEFAULT_LOW = { 'nps' => 6, 'rating' => 2, 'ces' => 3 }.freeze
  MAX = 25 # 2026-12-18: antes 10 (una entrevista de diagnóstico trae ~20)
  MAX_OPTIONS = 8

  module_function

  def normalize(list)
    rows = Array(list).first(MAX).filter_map.with_index { |row, i| question(row.to_h.stringify_keys, i) }
    keys = rows.pluck('key')
    rows.each do |row|
      row.delete('show_if') unless row['show_if'] && keys.index(row['show_if']['key']).to_i < keys.index(row['key'])
      fit_show_if(row, rows)
    end
    rows.uniq { |row| row['key'] }
  end

  def question(row, index)
    type = row['type'].to_s.presence_in(TYPES)
    text = row['text'].to_s.squish.first(300)
    return if type.nil? || text.blank?

    { 'key' => key(row['key'], index), 'type' => type, 'text' => text, 'required' => row.fetch('required', true) != false,
      'low' => low(type, row['low']), 'options' => options(type, row['options']), 'show_if' => show_if(row['show_if']) }.compact
  end

  def key(raw, index) = raw.to_s.parameterize(separator: '_').first(20).presence || "q#{index + 1}"

  def low(type, raw)
    return (raw.to_s == 'yes' ? 'yes' : 'no') if type == 'yesno'
    return unless SCORED.include?(type)

    value = raw.presence&.to_i || DEFAULT_LOW[type]
    value.clamp(RANGES[type].min, RANGES[type].max)
  end

  def options(type, raw)
    return unless type == 'choice'

    Array(raw).map { |o| o.to_s.squish.first(80) }.compact_blank.uniq.first(MAX_OPTIONS)
  end

  def show_if(raw)
    raw = raw.to_h.stringify_keys
    return if raw['key'].blank?
    return { 'key' => raw['key'].to_s, 'equals' => raw['equals'].to_s.squish.first(80) } if raw['equals'].present?
    return if raw['below'].blank?

    { 'key' => raw['key'].to_s, 'below' => raw['below'].to_i }
  end

  # La condición según la pregunta de la que depende: con calificación, «salió menor a»; con sí/no, 'yes' | 'no'; con
  # opciones, una de ellas tal cual. Si no cuadra, la pregunta se hace siempre.
  def fit_show_if(row, rows)
    rule = row['show_if']
    return unless rule

    source = rows.find { |q| q['key'] == rule['key'] }
    fitted = source && fitted_rule(source, rule)
    fitted ? row['show_if'] = fitted : row.delete('show_if')
  end

  def fitted_rule(source, rule)
    case source['type']
    when *SCORED then rule['below'] ? rule.slice('key', 'below') : nil
    when 'yesno' then equals(rule, yes_no(rule['equals']))
    when 'choice' then equals(rule, source['options'].find { |o| o.casecmp?(rule['equals'].to_s) })
    end
  end

  def equals(rule, answer) = answer && { 'key' => rule['key'], 'equals' => answer }

  # ¿Se hace esta pregunta con lo que ya contestó? (show_if)
  def asked?(question, answers)
    rule = question['show_if']
    return true unless rule

    value = answers.dig(rule['key'], 'value')
    return value.to_s.casecmp?(rule['equals'].to_s) if rule['equals']

    value.is_a?(Numeric) && value < rule['below']
  end

  # La respuesta cruda (lo que llega de la página, WhatsApp o la captura) al valor que se guarda; nil si no sirve.
  def value(question, raw)
    case question['type']
    when *SCORED then score(question['type'], raw)
    when 'yesno' then yes_no(raw)
    when 'choice' then question['options'].find { |o| o.casecmp?(raw.to_s.strip) }
    when 'staff' then raw.to_s.strip.presence&.to_i
    else raw.to_s.strip.first(2000).presence
    end
  end

  def score(type, raw)
    number = raw.to_s[/\d+/]&.to_i
    number if number && RANGES[type].cover?(number)
  end

  def yes_no(raw)
    text = I18n.transliterate(raw.to_s.downcase.strip)
    return 'yes' if text.match?(/\A(si|s|yes|claro|1)\b/)

    'no' if text.match?(/\A(no|n|0)\b/)
  end

  # ¿Esta respuesta cuenta como baja?
  def low?(question, value)
    return false if value.nil?
    return value == question['low'] if question['type'] == 'yesno'
    return value <= question['low'].to_i if SCORED.include?(question['type'])

    false
  end
end
