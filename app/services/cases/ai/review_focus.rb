# frozen_string_literal: true

# Informes › Análisis de conversaciones — el «Enfoque» (Ventas, Atención a clientes, Soporte): qué puntos califica
# Dali al revisar a una persona o al equipo, y cómo se limpia lo que contesta (semáforo verde / amarillo / rojo).
module Cases::Ai::ReviewFocus
  FOCUSES = %w[sales service support].freeze
  LEVELS = %w[green yellow red].freeze
  CRITERIA = {
    'sales' => {
      'speed' => 'Contesta rápido y no deja clientes sin respuesta',
      'needs' => 'Pregunta qué necesita el cliente antes de ofrecer',
      'next_step' => 'Pide el siguiente paso (cotización, cita, pago, pedido)',
      'objections' => 'Maneja objeciones, sobre todo de precio',
      'follow_up' => 'Da seguimiento cuando el cliente deja de contestar'
    },
    'service' => {
      'speed' => 'Contesta rápido y no deja clientes sin respuesta',
      'solves' => 'Resuelve lo que pide el cliente',
      'clarity' => 'Explica claro y completo',
      'tone' => 'Tono amable y empático',
      'follow_up' => 'Da seguimiento hasta cerrar el tema'
    },
    'support' => {
      'diagnosis' => 'Entiende el problema (pregunta lo necesario)',
      'solves' => 'Lo resuelve o da una solución clara',
      'escalates' => 'Escala a tiempo cuando no puede resolver',
      'clarity' => 'Explica los pasos claros',
      'tone' => 'Tono amable y paciente'
    }
  }.freeze
  ROLES = { 'sales' => 'gerente de ventas que entrena a su equipo', 'service' => 'jefe de atención a clientes',
            'support' => 'jefe de soporte técnico' }.freeze

  module_function

  def focus(value) = FOCUSES.include?(value.to_s) ? value.to_s : 'sales'

  def role(focus) = ROLES[focus]

  def criteria_text(focus) = CRITERIA[focus].map { |key, label| "  #{key}: #{label}" }.join("\n")

  # [{ key, label, level, why, example }] los cinco, en el orden del enfoque; el que Dali no calificó sale «none» (gris:
  # sin datos en la muestra), nunca inventado.
  def scores(list, focus, ids)
    given = Array(list).select { |s| s.is_a?(Hash) }.index_by { |s| s['key'].to_s }
    CRITERIA[focus].map do |key, label|
      row = given[key].to_h
      level = LEVELS.include?(row['level'].to_s) ? row['level'].to_s : 'none'
      { 'key' => key, 'label' => label, 'level' => level, 'why' => row['why'].to_s.strip.first(240),
        'example' => Cases::Ai::ConversationSample.number(row['example'], ids) }
    end
  end
end
