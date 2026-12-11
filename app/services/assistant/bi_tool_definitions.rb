# frozen_string_literal: true

# Asistente (Dali) — las funciones del Tablero de control (Assistant::BiTools).
module Assistant::BiToolDefinitions
  def self.fn(*args) = Assistant::ToolDefinitions.fn(*args)
  def self.str(description) = Assistant::ToolDefinitions.str(description)
  def self.int(description) = Assistant::ToolDefinitions.int(description)

  PERIOD = { type: 'string', enum: Bi::Period::NAMES, description: 'Periodo con nombre (por omisión this_month)' }.freeze

  ALL = [
    fn('bi_search_metrics', 'Busca en el catálogo de métricas de la empresa (ventas, embudo, cotizaciones, clientes, atención, ' \
                            'cobranza, tareas, servicio, IA) la que contesta la pregunta. Úsala antes de bi_ask si no sabes la clave.',
       { text: str('Lo que quiere saber, con sus palabras') }, %w[text]),
    fn('bi_ask', 'Un dato del negocio con el catálogo de métricas (Tablero de control): el número, contra el periodo anterior o ' \
                 'el año pasado, la meta si hay, desglose por un corte y la lista del «quién». Para cualquier cifra que no ' \
                 'cubran las funciones de ventas. Nunca calcules tú.',
       { metric: str('Clave de bi_search_metrics, p. ej. sales.won_amount'), question: str('La pregunta, si no sabes la clave'),
         period: PERIOD, from: str('Inicio YYYY-MM-DD (solo con fechas exactas)'), to: str('Fin YYYY-MM-DD'),
         compare: { type: 'string', enum: %w[previous last_year] },
         dimension: { type: 'string', enum: %w[seller client product stage reason type source], description: 'Desglose (solo los de la métrica)' },
         seller: str('Nombre del vendedor (opcional)'), who: { type: 'boolean', description: 'Traer la lista del «quién»' } }),
    fn('bi_list_dashboards', 'Sus tableros de control guardados y cuántos indicadores están en rojo, amarillo y verde.', {}),
    fn('bi_show_dashboard', 'Un tablero de control con el semáforo de cada indicador (¿cómo va mi tablero de ventas?, ¿qué está en rojo?).',
       { dashboard_id: int('Id del tablero (de bi_list_dashboards)'), name: str('Nombre del tablero si no sabes el id'),
         only_alerts: { type: 'boolean', description: 'Solo lo que está en rojo o amarillo' }, period: PERIOD,
         seller: str('Ver los números de un vendedor') }),
    fn('bi_proposals', 'Lo que propusieron los indicadores en rojo (tareas para atender) y esperan aprobación.', {}),
    fn('propose_bi_decision', 'Propone aprobar (se crea la tarea) o descartar una propuesta de un indicador. Requiere confirmación. ' \
                              'El id SOLO sale de bi_proposals (id) o de bi_show_dashboard (proposal_id): nunca lo inventes.',
       { intervention_id: int('Id de bi_proposals o proposal_id de bi_show_dashboard'), decision: { type: 'string', enum: %w[approve reject] } },
       %w[intervention_id decision]),
    fn('bi_report_gap', 'Anota lo que pidió y Kontrolya no tiene, para que nunca se quede en «no hay el dato»: B = los datos ' \
                        'están en Kontrolya pero falta la métrica; C = vive en su sistema administrativo y no lo traemos (compras, ' \
                        'proveedores, inventario y existencias, cuentas por pagar, facturas, gastos, contabilidad); D = nadie lo captura.',
       { question: str('Lo que pidió'), case: { type: 'string', enum: %w[B C D] }, missing: str('Qué falta exactamente') },
       %w[question case]),
    fn('bi_add_indicator', 'Abre Dali · Constructor › Tableros con el pedido para agregarlo a un tablero (solo el Administrador; ' \
                           'tú no guardas tableros).',
       { request: str('Lo que quiere controlar, con sus palabras y la meta si la dijo') }, %w[request])
  ].freeze
end
