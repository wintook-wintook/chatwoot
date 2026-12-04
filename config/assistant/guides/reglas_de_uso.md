---
key: reglas_de_uso
title: Reglas de uso del equipo
areas: [settings]
keywords: [reglas de uso, reglas, auditoria, auditar, cumplimiento, cumplen, supervisar vendedores, orden, siguiente paso, agente de seguimiento, cierre vencido, tareas vencidas, agendadas sin reporte, estancadas, oportunidad completa, cotizacion sin seguimiento, conversaciones sin responder, pospuestas, tolerancia, dias de gracia, puntaje de tareas]
pages: [usage_rules, task_scoring, my_summary_rules]
sources:
  - app/javascript/dashboard/views/gestorTickets/usageRules/*.vue
  - app/services/usage_rules/*.rb
  - app/javascript/dashboard/views/gestorTickets/home/usageRules/*.vue
  - app/controllers/api/v1/accounts/usage_rules_audits_controller.rb
reviewed: 2026-12-04
---
## Para qué sirve
Para decidir qué se le revisa a cada usuario y saber si trabaja con orden: que sus casos tengan siguiente paso, que sus oportunidades tengan agente de seguimiento, que no deje tareas vencidas, etc. Las reglas las elige el administrador; cada quien verá cómo va y supervisores y administradores verán a todo el equipo.

## Dónde está
- Ajustes › Reglas de uso, pestaña «Reglas a auditar» (solo administradores).
- En la misma opción, la pestaña «Puntaje de tareas» es el orden de Mi día (antes era su propia opción).

## Cómo se hace
### Elegir qué se revisa
1. Entra a Ajustes › Reglas de uso › «Reglas a auditar».
2. Las reglas vienen por área. Casos: «Casos abiertos con siguiente paso» (una tarea pendiente, una agendada, una tarea que se repite o un agente contestando su conversación; las pospuestas no se revisan). Ventas: «Oportunidades con agente de seguimiento», «Cierre estimado al día», «Oportunidades sin estancarse», «Oportunidad completa» (monto y fecha de cierre) y «Cotización con seguimiento». Agenda y tareas: «Sin tareas vencidas», «Agendadas reportadas o movidas» y «Tareas sin posponer de más». Conversaciones: «Conversaciones respondidas».
3. Prende o apaga cada una con su interruptor. De entrada van prendidas: siguiente paso, agente de seguimiento, cierre al día, tareas vencidas y agendadas sin reportar.
4. Si la regla tiene tolerancia, escribe los «Días de gracia», «Horas de gracia» o «Veces» (por ejemplo, 24 horas para reportar una agendada).
5. Pulsa «Guardar». «Restaurar» regresa lo de fábrica (luego guarda).

### Ver cómo va cada quien
1. Entra a Inicio › Mi resumen, pestaña «Cómo voy» (arriba sale «Mi semana»; abajo, las reglas).
2. Si tu rol solo ve lo suyo, ves tu tarjeta: un anillo con tu % de cumplimiento (verde 90 % o más, ámbar 70–89 %, rojo menos de 70 %) y una barra por regla con cuántas cosas están en orden («9/11»).
3. Si eres supervisor o administrador (con «todo» o «ver» en el área de la regla), arriba ves «Cómo va el equipo» en cada regla y abajo una tarjeta por persona, la que va peor primero, con lo que incumple («3 · sin agente»). Filtra por equipo o marca «Solo los que incumplen». Pulsa una tarjeta para ver su detalle y «Ver a todo el equipo» para regresar.
4. «Corregir» abre la lista de lo que no cumple (casos, tareas, agendadas o conversaciones); pulsa uno para abrirlo y arreglarlo.
5. «Oportunidades sin estancarse», «Cotización con seguimiento» y «Tareas sin posponer de más» se pueden prender, pero todavía no se revisan («pronto»).

## Preguntas frecuentes
- ¿Dónde veo quién cumple? En Inicio › Mi resumen, pestaña de reglas de uso (cada quien lo suyo; supervisor y administrador, todo el equipo).
- ¿Un vendedor puede cambiar las reglas? No, solo el administrador.
- ¿Y el puntaje de tareas? Está en la otra pestaña de esta misma opción (guía [[ajustes_catalogos]]).
