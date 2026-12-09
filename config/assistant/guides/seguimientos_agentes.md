---
key: seguimientos_agentes
title: Seguimientos de los agentes (lista y dashboard)
areas: [ai_agents, campaigns]
keywords: [seguimientos, lista de seguimientos, seguimientos de agentes, seguimientos activos, seguimientos vencidos, solo vencidos, seguimiento pausado, pausar seguimiento, reanudar seguimiento, cancelar seguimiento, filtrar seguimientos, agente ia, que esta haciendo el agente, a quien le esta escribiendo, objetivo cumplido, fallido, programado, pendiente, dashboard de campanas, dashboard de seguimientos, intencion, control, entrega de mensajes, embudo de intencion, interesados, citas, rechazos, entregados, no entregados]
pages: [trackings, campaigns_dashboard, ai_agents]
sources:
  - app/javascript/dashboard/views/contactTrackings/TrackingsTable.vue
  - app/javascript/dashboard/views/contactTrackings/Dashboard.vue
  - app/javascript/dashboard/routes/dashboard/contactTrackings/routes.js
reviewed: 2026-12-09
---
## Para qué sirve
Un seguimiento es el trabajo de un agente IA con un contacto: le escribe sus intentos, le contesta y termina cuando logra el objetivo, el contacto no contesta o alguien lo detiene. Los crean las campañas de agentes IA, «Delegar seguimiento» con un agente entrenado (Agentes IA › Agentes a medida, [[ai_agents]]), las reglas de automatización y los Agentes listos al atender una bandeja.
Aquí ves todos los seguimientos de la cuenta en una lista, y en el Dashboard sus números.
Los del Seguimiento IA (el rápido de «Delegar seguimiento») no salen aquí: se ven en la conversación, el caso y la ficha del contacto (ver [[seguimiento_ia]]).

## Dónde está
- Agentes IA › Seguimientos ([[trackings]]): la lista.
- Campañas › Dashboard ([[campaigns_dashboard]]), también en Informes › Dashboard de campañas: los números de todos los seguimientos.

## Cómo se hace
### Buscar y filtrar seguimientos
1. Entra a Agentes IA › Seguimientos. La lista muestra Contacto, Estado, Objetivo, Programado, Canal, Agente IA y Acciones.
2. Escribe en el buscador («Contacto u objetivo…») para buscar por contacto o por objetivo.
3. Pulsa «Filtros» y elige «Estado», «Canal», «Agente IA», «Desde» y «Hasta». Marca «Solo vencidos» para ver los que ya debieron moverse. Pulsa «Aplicar filtros»; «Limpiar» los quita.
4. Los filtros puestos salen como etiquetas arriba de la lista; la ✕ de cada una lo quita.

### Pausar, reanudar o cancelar uno
1. En su renglón pulsa «···» (Acciones).
2. «Ir a la conversación» abre la plática y «Ver contacto», su ficha.
3. «Pausar» (si está pendiente, programado o activo) deja de escribirle; «Reanudar» (si está pausado) lo regresa; «Cancelar» lo termina.

### Ver los números (Dashboard)
1. Entra a Campañas › Dashboard.
2. Arriba filtra por fechas, «Canal», «Agente IA» y «Estado» y pulsa «Aplicar» («Limpiar» los quita).
3. Ves tres grupos: «🎯 Intención» (Interesados, Citas, Objetivo cumplido, Rechazos), «⚙️ Control» (Activos, Pausados, Vencidos, Cancelados, Fallidos) y «📬 Entrega de Mensajes» (Entregados, Enviados, No entregados).
4. Abajo, «Seguimientos por estado», el «Embudo de intención» (Creados, Respondieron, Interesados, Citas) y las listas «📅 Próximas citas» y «⚠️ Vencidos».

## Reglas y límites
- Estados: Pendiente, Programado, Activo, Pausado, Completado, Objetivo cumplido, Cancelado y Fallido. Uno completado, con objetivo cumplido, cancelado o fallido ya no se puede cancelar.
- Una conversación solo tiene un seguimiento vivo a la vez.
- Si una persona del equipo le escribe al cliente, el agente se hace a un lado en esa conversación.
- Las campañas con Vendedor IA tienen además sus propios Resultados dentro de la campaña (ver [[campanas_eventos]]).

## Preguntas frecuentes
- ¿Por qué no veo el seguimiento que delegué? Si fue con el Seguimiento IA (el formulario «¿Qué quieres lograr?»), se ve en la conversación, no aquí.
- ¿Qué es «vencido»? Un seguimiento pendiente o programado cuya fecha programada ya pasó y no ha arrancado.
- ¿Desde aquí se crea un seguimiento? No: nacen de una campaña, de «Delegar seguimiento» › «Seleccionar agente entrenado», de una regla de automatización o de un Agente listo.

## Quién puede
Agentes IA › Seguimientos lo ven quienes tienen el área Agentes IA (por omisión, Administrador y Supervisor). El Dashboard sale en el menú de quienes tienen el área Campañas.
