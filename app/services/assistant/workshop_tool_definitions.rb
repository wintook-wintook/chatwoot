# frozen_string_literal: true

# Asistente (Dali) — funciones del taller (formato de OpenAI). Lo que hacen vive en Assistant::WorkshopTools.
module Assistant::WorkshopToolDefinitions
  D = Assistant::ToolDefinitions

  ALL = [
    D.fn('find_equipment', 'Busca un equipo del taller por su identificador (placas, número económico o serie): dueño, ' \
                           'última lectura (km/horas), la orden abierta con su etapa, fecha promesa y refacciones que ' \
                           'espera, y sus últimas órdenes; si es de tu empresa (uso interno), lo gastado (spent). Úsala con ' \
                           '«¿qué le hicimos al ABC-123?», «¿ya está el ECO-12?», «¿cuánto llevamos gastado en la grúa 3?».',
         { identifier: D.str('Placas, número económico o serie, como lo dijo') }, %w[identifier]),
    D.fn('workshop_orders', 'Órdenes del taller abiertas con su etapa, equipo, técnico, fecha promesa y días en la etapa. ' \
                            'filter: waiting_parts (esperando refacción), waiting_authorization, overdue (pasó la fecha ' \
                            'promesa), ready (listas para entregar) o vacío (todas); min_days: solo las que llevan al ' \
                            'menos esos días en la etapa.',
         { filter: { type: 'string', enum: %w[waiting_parts waiting_authorization overdue ready] },
           min_days: D.int('Días mínimos en la etapa, opcional') })
  ].freeze
end
