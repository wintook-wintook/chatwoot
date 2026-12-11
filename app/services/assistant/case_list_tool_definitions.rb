# frozen_string_literal: true

# Asistente (Dali) — 2026-12-09: la lista de casos abiertos (soporte, oportunidades, órdenes de trabajo, proyectos). Antes
# «¿cuántos casos abiertos hay?» se contestaba con las conversaciones. Lo que hace vive en Assistant::CaseListTools.
module Assistant::CaseListToolDefinitions
  D = Assistant::ToolDefinitions

  ALL = [
    D.fn('list_cases', 'Casos ABIERTOS (no conversaciones): cuántos hay y cuáles, del usuario o de todos los que puede ver, ' \
                       'por clase y los más viejos, los vencidos o los más nuevos. Úsala con «¿cuántos casos abiertos ' \
                       'tengo?», «¿cuál es el caso más viejo?», «órdenes de trabajo pendientes», «tickets de soporte sin ' \
                       'cerrar», «casos de Ana».',
         { case_class: { type: 'string', enum: %w[all support commercial work_order project],
                         description: 'all (por omisión), support = soporte, commercial = oportunidades, work_order, project' },
           whose: { type: 'string', enum: %w[all mine], description: 'all = todos los que puede ver (por omisión), mine = los suyos' },
           assignee_id: D.int('Solo los de esta persona del equipo (id de team_members)'),
           order: { type: 'string', enum: %w[oldest newest overdue], description: 'oldest (por omisión), newest u overdue = vencidos' } })
  ].freeze
end
