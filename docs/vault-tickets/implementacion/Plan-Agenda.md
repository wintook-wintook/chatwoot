# Plan — Agenda: tareas con o sin caso

> ⚠️ **Cambio del usuario (2026-10-30), manda sobre lo de abajo:** en Google todo lleva hora. El
> calendario crea solo **tareas agendadas**; las tareas sin hora no son del calendario,
> nunca van a Google ni salen en el calendario. Un evento de todo
> el día se queda solo en Google. Migraciones: `20261104100000_add_agenda_link_to_case_meetings`,
> `20261104110000_add_quick_capture_to_case_tasks` (captura rápida: tarea sin caso, solo en Kontrolya).

> Estado: ✅ **A1–A3 hechos** (2026-10-30, rama `feat/identidad_agente_organizacion_llamadas`, sin commit).
> Falta probarlo en navegador con una cuenta de Google real.
> Migración al desplegar: `20261104100000_add_agenda_link_to_case_tasks_and_meetings`.

## Decisiones del usuario (2026-10-30)
- Lo agendado directo **es una tarea**, la misma de los casos: sin hora = tarea; con hora = tarea
  agendada. No hay tabla aparte ni caso automático.
- Debe llevar **contacto y organización**. El caso es opcional: un combo muestra los casos abiertos
  del contacto u organización.
- La tarea guarda el **id del evento de Google**; así se sabe que un evento tiene tarea.
- Lo creado directo en Google **no** crea tarea solo: al abrirlo en Kontrolya se pide el contacto.
- La tarea agendada de un caso sigue creando su evento en Google: uno solo, sin duplicar.

## Decisiones tomadas al programar (propuestas aceptadas con «hazlo»)
- Contacto obligatorio, salvo casilla **«Interno, sin cliente»**, que se queda solo en Google.
- Contacto sin organización: se permite (la organización es opcional en el sistema).
- Con caso, contacto y organización salen del caso; `contact_id`/`organization_id` quedan vacíos.
- La línea «Tarea en Kontrolya: …» **no** va en eventos con invitados: el cliente vería una liga interna.
- Borrar una tarea borra su evento de Google. Si borran el evento, la tarea sigue, sin evento.
- Las series siguen siendo solo de casos.

## A1 — Base
| Pieza | Dónde |
|---|---|
| Caso opcional, contacto, organización, id de Google en tareas | migración, `AgendaLink`, `CaseTask`, `CaseMeeting` |
| Folio sin caso: consecutivo de la cuenta; al ligar toma el del caso | `assign_sequence`, `AgendaItems::Linker` |
| Se mueven con «Cambiar de organización» | `Organizations::ContactRecords::KINDS` |
| Bandeja, Mi día y ficha del contacto | `Cases::TasksInboxQuery` (`left_joins` al ordenar por caso) |
| ⚠️ `NOT IN` con NULL dejaba vacías las órdenes sin programar | `Field::DispatchBoard#unscheduled_orders` |

## A2 — Sincronización y API
| Pieza | Dónde |
|---|---|
| API: lista, casos para el combo, alta, editar, ligar, borrar (área Agenda) | `AgendaItemsController` |
| Alta desde formulario o desde un evento de Google | `AgendaItems::Creator` |
| Tarea ↔ evento de todo el día | `TaskMirror`, `TaskSyncJob`, `EventDeleteJob`, `TaskReconcile` |
| Tarea agendada sin caso ↔ Google | `GoogleMirrorService`, `ReconcileService.without_case`, `CalendarPushJob` |
| Línea hacia la tarea | `EventLine`, `EventLineJob` |

## A3 — Calendario
| Pieza | Dónde |
|---|---|
| Funciona sin Google conectado; muestra lo de Kontrolya y lo de Google sin repetir | `GoogleCalendarView.vue`, `CalendarView.vue` |
| Evento sin tarea con borde punteado; con tarea, título + cliente | `CalendarView.vue` |
| Formulario: contacto, organización, combo de casos, interno; también desde la conversación | `CreateEventModal.vue`, `ContactInfo.vue` |
| Lista de Tareas y Mi día sin caso | `Tasks.vue`, `MyDayTaskRow.vue`, `MyDay.vue` |

Specs: `agenda_items_spec.rb`, `spec/services/agenda_items/sync_spec.rb`, `CreateEventModal.spec.js`.

## Límites conocidos
- El aviso de Google solo vigila el calendario **principal** (ya era así): cambios hechos en Google en
  otro calendario no regresan solos.
- El menú Calendario sigue dependiendo de que la cuenta tenga la función `google_calendar`.
- El calendario muestra solo lo propio a todos los roles (tareas asignadas y tareas agendadas que organiza).
