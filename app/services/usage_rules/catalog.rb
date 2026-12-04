# frozen_string_literal: true

# Reglas de uso (capacidad de núcleo N-REGLAS): lo que se audita a cada usuario para saber si
# trabaja con orden. El administrador las prende o apaga y cambia su tolerancia en Ajustes ›
# Reglas de uso › Reglas a auditar; lo guardado vive en CaseSetting#usage_rules (solo lo que
# difiere de aquí).
#
#   area     de qué área es (decide, con Roles y permisos, quién ve a quién al auditar)
#   on       prendida de entrada
#   unit     qué mide la tolerancia (days · hours · times); sin unit no tiene tolerancia
#   value    tolerancia de entrada · min/max su rango
module UsageRules::Catalog
  RULES = {
    'next_step' => { area: 'cases', on: true },
    'follow_up_agent' => { area: 'sales', on: true },
    'close_date' => { area: 'sales', on: true, unit: 'days', value: 0, min: 0, max: 60 },
    'overdue_tasks' => { area: 'agenda', on: true, unit: 'days', value: 1, min: 0, max: 30 },
    'unreported_meetings' => { area: 'agenda', on: true, unit: 'hours', value: 24, min: 0, max: 168 },
    'stale_opportunities' => { area: 'sales', on: false, unit: 'days', value: 15, min: 1, max: 180 },
    'complete_opportunity' => { area: 'sales', on: false },
    'quote_follow_up' => { area: 'sales', on: false, unit: 'days', value: 5, min: 1, max: 60 },
    'unanswered_conversations' => { area: 'conversations', on: false, unit: 'hours', value: 4, min: 1, max: 72 },
    'postponed_tasks' => { area: 'agenda', on: false, unit: 'times', value: 3, min: 1, max: 20 }
  }.freeze

  module_function

  def keys = RULES.keys

  # Lo de fábrica, para la pantalla (área, unidad, rango y «Restaurar»).
  def definitions
    RULES.map { |key, rule| { key: key }.merge(rule) }
  end

  # { 'next_step' => { 'on' => true, 'value' => nil }, … } con lo guardado encima de lo de fábrica.
  def effective(saved)
    saved = saved.to_h
    RULES.to_h do |key, rule|
      own = saved[key].to_h
      on = own.key?('on') ? own['on'] == true : rule[:on]
      value = rule[:unit] ? (own['value'] || rule[:value]) : nil
      [key, { 'on' => on, 'value' => value }]
    end
  end

  # Lo que llega de la pantalla → solo reglas conocidas, on en verdadero/falso y la tolerancia
  # entera dentro de su rango; se guarda solo lo que difiere de fábrica.
  def normalize(raw)
    input = raw.respond_to?(:to_unsafe_h) ? raw.to_unsafe_h : raw.to_h
    input.stringify_keys.slice(*keys).each_with_object({}) do |(key, value), out|
      rule = RULES[key]
      own = normalize_rule(rule, value.to_h.stringify_keys)
      out[key] = own if own.present?
    end
  end

  def normalize_rule(rule, value)
    own = {}
    on = value.key?('on') ? ActiveModel::Type::Boolean.new.cast(value['on']) == true : rule[:on]
    own['on'] = on unless on == rule[:on]
    tolerance = normalize_value(rule, value)
    own['value'] = tolerance unless tolerance.nil? || tolerance == rule[:value]
    own
  end

  # Entero dentro del rango de la regla; nil si no tiene tolerancia o no llegó.
  def normalize_value(rule, value)
    return unless rule[:unit] && value.key?('value')

    Integer(value['value'].to_s, exception: false)&.clamp(rule[:min], rule[:max])
  end
end
