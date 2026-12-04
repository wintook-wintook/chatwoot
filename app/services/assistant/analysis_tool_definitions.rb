# frozen_string_literal: true

# Asistente (Dali) — análisis de conversaciones (Informes › Análisis de conversaciones). Lo que hace vive en
# Assistant::AnalysisTools.
module Assistant::AnalysisToolDefinitions
  D = Assistant::ToolDefinitions

  ALL = [
    D.fn('conversation_analysis', 'Analiza una muestra de las conversaciones con clientes del período: de qué hablan, ' \
                                  'quejas que se repiten, ventas que se escapan y clientes molestos. Úsala con «dame un ' \
                                  'análisis de las conversaciones», «¿de qué se quejan los clientes?», «¿qué ventas se ' \
                                  'nos escapan?». Cuesta tokens: solo si lo piden. Sin fechas = últimos 7 días.',
         { from: D.str('Fecha inicial YYYY-MM-DD'), to: D.str('Fecha final YYYY-MM-DD'),
           sample_size: D.int('Cuántas conversaciones leer (10 a 150, por omisión 100)') })
  ].freeze
end
