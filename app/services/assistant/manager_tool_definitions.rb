# frozen_string_literal: true

# Asistente (Dali) — lo que pregunta quien dirige. Lo que hace vive en Assistant::ManagerTools.
module Assistant::ManagerToolDefinitions
  D = Assistant::ToolDefinitions

  ALL = [
    D.fn('business_summary', 'Cómo va el negocio (Mi negocio): lo que necesita atención hoy (promesas de pago vencidas, ' \
                             'conversaciones sin atender, SLA vencidos, visitas vencidas, proyectos atrasados), ventas, ' \
                             'soporte (primera respuesta, SLA, satisfacción), órdenes, proyectos, conversaciones y quién ' \
                             'tiene más vencido. Úsala con «¿cómo va el negocio?», «¿qué necesita mi atención hoy?», ' \
                             '«¿cómo estamos atendiendo?».',
         { period: { type: 'string', enum: %w[week month last_month], description: 'week = últimos 7 días (por omisión)' } }),
    D.fn('team_status', 'El equipo por persona: tareas vencidas y de hoy, casos abiertos y lo que reportó hoy. Úsala con ' \
                        '«¿quién trae más pendientes vencidos?», «¿quién no ha reportado actividad hoy?», «¿cómo va el equipo?».',
         { user_id: D.int('Solo esa persona (de team_members); vacío = todo el equipo') }),
    D.fn('collections_status', 'Cobranza: cuánto nos deben y de cuándo (antigüedad), cuánto se cobró en 30 días, los clientes ' \
                               'más vencidos y las promesas de pago de hoy o vencidas. Úsala con «¿cuánto nos deben?», ' \
                               '«¿quién está vencido?», «¿qué promesas de pago vencen hoy?».', {}),
    D.fn('contracts_due', 'Contratos que vencen en los próximos días (y si ya se mandó la cotización de renovación) y pólizas ' \
                          'que llevan 80 % o más de sus horas, casos o visitas. Úsala con «¿qué contratos vencen este mes?», ' \
                          '«¿qué pólizas se están quedando sin horas?».',
         { days: D.int('Días hacia adelante, por omisión 30') })
  ].freeze
end
