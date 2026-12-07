# frozen_string_literal: true

# Asistente (Dali) — análisis de conversaciones (Informes › Análisis de conversaciones). Lo que hace vive en
# Assistant::AnalysisTools.
module Assistant::AnalysisToolDefinitions
  D = Assistant::ToolDefinitions

  ALL = [
    D.fn('conversation_analysis', 'Analiza conversaciones con clientes del período. Sin persona: del equipo (de qué hablan, ' \
                                  'quejas, ventas que se escapan, clientes molestos). Con person: evalúa a esa persona ' \
                                  '(«analiza a Juan», «¿cómo vende Ana?»; «¿cómo voy?», «analiza mis conversaciones» = ' \
                                  'person «yo»): semáforo por punto, qué hace bien, qué mejorar y ventas que se le escapan. ' \
                                  'compare=true: compara a todo el equipo. focus: sales (por omisión), service (atención a ' \
                                  'clientes) o support (soporte). Cuesta tokens: solo si lo piden. Sin fechas = últimos 7 días.',
         { from: D.str('Fecha inicial YYYY-MM-DD'), to: D.str('Fecha final YYYY-MM-DD'),
           sample_size: D.int('Cuántas conversaciones leer (10 a 150, por omisión 100)'),
           person: D.str('Nombre de la persona a evaluar, o «yo» para quien pregunta'),
           compare: { type: 'boolean', description: 'true para comparar a todo el equipo' },
           focus: { type: 'string', enum: %w[sales service support], description: 'Enfoque; por omisión sales' } }),
    D.fn('attention_report', 'Números de atención sin IA (Informes › Por usuario): cuánto tardamos en contestar (tiempo ' \
                             'típico de primera respuesta y de respuesta), quién tiene clientes esperando ahora, qué tanto ' \
                             'se contesta en menos de 5 minutos, oportunidades y lo que contestó la IA. «¿Cuánto tardamos en ' \
                             'contestar?», «¿quién deja más clientes sin respuesta?», «¿qué tan rápido contesta Ana?». Sin ' \
                             'fechas = últimos 30 días. Es barato: úsalo antes que conversation_analysis para preguntas de tiempos.',
         { from: D.str('Fecha inicial YYYY-MM-DD'), to: D.str('Fecha final YYYY-MM-DD'),
           person: D.str('Nombre de una persona, o «yo» para quien pregunta') })
  ].freeze
end
