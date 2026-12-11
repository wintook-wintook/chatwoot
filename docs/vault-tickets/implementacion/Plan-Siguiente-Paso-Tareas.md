# Plan — Siguiente paso al concluir una tarea

**Origen (2026-12-11):** el usuario lo planteó con un caso real. En Mi día alguien llama o le da seguimiento a un cliente, y el cliente dice «búscame hasta enero». ¿Cómo se resuelve? ¿Hace falta concluir con un siguiente paso?

**Estado:** solo el plan; nada empezado. Cada punto espera el «sí» del usuario.

## Cómo está hoy
- **Concluir** pide el reporte de cierre (`TaskReportModal.vue`): qué se hizo, el resultado (`TaskOutcome`: Logrado, No contestó, Reprogramar, No se pudo) y el tiempo. «Reprogramar» **no hace nada**: solo queda escrito.
- **«Pasar a mañana»** (`Tasks.vue#postpone`) solo cambia `planned_on` a mañana.
- **El caso sí tiene «Posponer»**, con «Retomar el» y motivo. Ese día la oportunidad regresa a su etapa y se avisa al responsable. Pero hay que ir al caso a hacerlo, aparte de concluir la tarea.
- **Una tarea que se repite** (`TaskRecurrence`, estado `paused`) se puede pausar, pero sin fecha de regreso. La llamada de cada semana sigue saliendo.
- **«Sin siguiente paso»** en el caso solo avisa después.

El problema: para lo de enero, el usuario tendría que concluir, crear a mano otra tarea para enero y además posponer el caso. Casi nadie lo hace, y el cliente se pierde.

## Reglas
- **Posponer ≠ concluir con siguiente paso:**
  - posponer es para cuando la tarea **no se hizo**;
  - el siguiente paso es para cuando **sí se habló** con el cliente y él pidió otra fecha.
- **Usar lo que ya existe:** tareas, tareas agendadas, Posponer del caso y pausar la serie.
- **Funciona igual en Mi día, en la bandeja de tareas, en el caso y por Dali.**
- **Lo nuevo va a los dos Dali:**
  - la guía de tareas y Mi día;
  - la herramienta de concluir.

## Etapas

| # | Qué | Dónde | Notas |
|---|---|---|---|
| S1 | **«¿Qué sigue?» en el reporte de cierre**, con tres opciones (detalle abajo) | `TaskReportModal.vue` + servidor al guardar el reporte | Lo principal. Sin migración |
| S2 | **Oportunidad abierta y fecha lejana** (más de 2 semanas): sale la casilla ya palomeada «Posponer también la oportunidad hasta esa fecha» | Mismo modal; usa el Posponer del caso que ya existe | El embudo y los informes no la cuentan como activa mientras tanto. Sin migración |
| S3 | **Tarea que se repite**: casilla «Pausar la serie hasta esa fecha». Ese día la serie vuelve sola | `TaskRecurrence` + `RunJob` | Migración pequeña: `resume_on` en `task_recurrences` |
| S4 | **«Pasar a mañana» → «Posponer ▾»**: mañana, la próxima semana o elegir fecha | `MyDayTaskRow.vue`, `Tasks.vue#postpone` | Es para cuando no se hizo |
| S5 | **Dali**: «concluye la llamada con Pérez, me dijo que lo busque en enero» hace S1 y S2 de una vez | Herramienta de concluir tarea + guía | Con propuesta y confirmación, como las demás |

**Las tres opciones de S1:**
- **Nada más:** termina ahí.
- **Volver a buscarlo:** con fecha y atajos («en 1 semana», «en 1 mes», «a principios del próximo mes» o «otra fecha»). Crea una tarea nueva:
  - con el mismo cliente, caso y responsable;
  - con el título «Seguimiento: …», que se puede cambiar;
  - con la nota del reporte, por ejemplo «el cliente pidió que lo buscaran en enero».
- **Agendar una cita:** crea una tarea agendada con hora, usando lo que ya hay de agendar.

Si el resultado es «Reprogramar» o «No contestó», ya viene escogido «Volver a buscarlo» y la fecha es obligatoria. Así un «Reprogramar» nunca queda sin siguiente paso.

**Orden recomendado:** S1 + S2 primero (resuelven el caso de «búscame en enero» sin migración), luego S3 y al final S4 y S5.

## Antes de empezar, el usuario decide
1. Si «¿Qué sigue?» sale **siempre** o solo cuando la tarea tiene cliente o caso. Las internas, como «pagar la luz», quizá no lo necesitan.
2. Si la regla de «Reprogramar» y «No contestó» debe servir también para los resultados que la cuenta agregue. Esto sería una casilla «pide siguiente paso» en cada resultado, en Ajustes.
3. Desde cuántos días se ofrece posponer la oportunidad (propuesta: 14).

## Pruebas
- **Spec del servidor:**
  - concluir con siguiente paso crea la tarea nueva con el mismo cliente, caso y responsable;
  - con la casilla, pospone el caso;
  - con «Reprogramar» y sin fecha, no deja guardar.
- **Spec de `RunJob`:** la serie pausada con `resume_on` vuelve ese día.
- **Pruebas de pantalla del modal:**
  - las tres opciones;
  - la fecha obligatoria.
- **En el navegador, en Mi día:**
  - concluir una llamada con «en 1 mes»;
  - ver la tarea nueva y el caso pospuesto.
  - Sin crear citas reales, que podrían ir a Google Calendar.
