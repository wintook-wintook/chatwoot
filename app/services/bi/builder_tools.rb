# frozen_string_literal: true

# Tablero de control — las herramientas de Dali · Constructor › Tableros (Bi::BuilderChat), formato de OpenAI.
module Bi::BuilderTools
  STR = { type: 'string' }.freeze
  NUM = { type: 'number' }.freeze

  def self.fn(name, description, properties, required = [])
    { type: 'function', function: { name: name, description: description,
                                    parameters: { type: 'object', properties: properties, required: required } } }
  end

  ALL = [
    fn('buscar_metricas', 'Busca en el catálogo de métricas de esta empresa (lo que sí existe).', { texto: STR }, %w[texto]),
    fn('probar_indicador', 'Calcula el indicador con datos reales y lo deja a la derecha para que lo guarde.',
       { metric: { type: 'string', description: 'Clave de buscar_metricas' }, titulo: STR,
         period: { type: 'string', enum: Bi::Period::NAMES, description: 'Solo métricas del periodo (flow)' },
         modo: { type: 'string', enum: %w[goal vs_previous vs_last_year trend informativo] },
         meta_fuente: { type: 'string', enum: %w[fixed budget suggested] }, meta: NUM,
         al_ritmo: { type: 'boolean', description: 'Comparar contra la meta a la altura del periodo' },
         empeora_amarillo: NUM, empeora_rojo: NUM,
         accion_amarillo: { type: 'string', enum: %w[notify task none] }, accion_rojo: { type: 'string', enum: %w[notify task none] } },
       %w[metric modo]),
    fn('anotar_no_hay', 'Anota lo que pidió y no existe (B: falta la métrica; C: vive en su sistema administrativo; D: nadie lo captura).',
       { pregunta: STR, caso: { type: 'string', enum: %w[B C D] }, falta: STR }, %w[pregunta caso]),
    fn('ver_plantillas', 'Plantillas de tablero que puede aplicar (6–8 indicadores con metas de arranque).', {})
  ].freeze
end
