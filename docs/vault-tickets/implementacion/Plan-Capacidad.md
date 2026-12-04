# Plan — Capacidad: que Kontrolya aguante al crecer

**Origen:** estudio de capacidad, parte 1 (2026-12-04). Revisión del código, sin tocar nada, en tres frentes: tareas
programadas, costo de las pantallas e índices.

**Cuando se hizo:** había ~100 usuarios y Kontrolya estaba por subir a productivo. Con 100 usuarios nada de esto
tumba el servidor; se nota como lentitud ocasional. Con cientos de usuarios sí.

## Hecho antes de subir (rama 4dic, 2026-12-04)
- **Mensajes programados:**
  - cada mensaje se aparta antes de enviarlo, así que dos corridas encimadas ya no lo mandan dos veces;
  - si falla, se suelta para reintentarlo.
- **Recordatorios de evento y «Último aviso»:** se marca «ya avisado» **antes** de mandarlo (`TrackingCampaigns::ReminderClaim`). Antes se marcaba después, y una campaña grande le volvía a escribir a los mismos.
- **13 índices**, en la migración `20261209140000_add_capacity_indexes`, creados CONCURRENTLY:
  - casos por responsable, por fecha de creación, SLA abiertos y resueltos;
  - seguimientos por plantilla;
  - tareas por vencimiento;
  - reuniones por organizador y activas por fecha;
  - clics de campaña;
  - eventos por tipo;
  - avisos y entregas por fecha;
  - movimientos del embudo.

## Lo que sigue, en orden

### Paquete A — Tareas programadas que crecen con las cuentas
| # | Qué | Problema | Arreglo |
|---|---|---|---|
| A1 | `CalendarAlertJob` (5 min) | Le pregunta a Google, uno por uno y sin timeout, por cada usuario conectado; con ~1,000 usuarios no termina en 5 min. El aviso duplicado tiene una carrera (get/setex). | Un trabajo por integración; timeout en HTTParty; `SET NX`; candado; dejar en paz los tokens revocados. Mejor aún: usar el canal push (`push_channel_id`) |
| A2 | `TrackingCampaigns::EventReminderJob` | Ya no repite, pero sigue en serie: llama a OpenAI por contacto y una campaña de 2,000 contactos tarda ~1 h | Que el cron solo reparta: un trabajo por seguimiento, o por lotes, en `campaign_dispatch`; `find_each` en lugar de `.to_a` |
| A3 | `Cases::Ai::FollowUpScanJob` (1 h) | OpenAI en serie, 20 casos por cuenta; con 100 cuentas tarda más de 1 h. `pending` se marca después de la llamada | Un trabajo por cuenta; marcar `pending` antes de llamar; candado |
| A4 | `ContactTrackings::ExecutePendingJob` (1 min) | `due_for_execution` incluye `active`, así que los atorados se encolan cada minuto para siempre | Quitar `active`; recuperar los atorados como `recover_stale`; reclamar con UPDATE…RETURNING |
| A5 | `AiFollowUps::DueJob` (1 min) | `limit(200)` sin orden; los de campañas pausadas ocupan el lote y los demás nunca salen | `order(:next_run_at)`; mover `next_run_at` si la campaña está callada; reclamar al encolar |
| A6 | `ScheduledMessagesDeliveryJob` | Los que fallan se reintentan cada minuto durante 3 días (~4,300 veces) | Columna `delivery_attempts` y marcarlos fallidos después de N intentos (va con migración) |
| A7 | `Notification::RemoveOldNotificationJob` | Borra uno por uno cada 5 min | `in_batches.delete_all`, una vez al día |
| A8 | `ErpCollection::ReminderDispatchJob` | Consulta en línea la base externa del cliente, sin límite de filas | Un trabajo por bot; timeout y límite |
| A9 | `CaseSlaMonitorJob` | Por caso: políticas y horario sin memoria; ciclo día por día desde `created_at` | `includes(:account)`; memorizar política y horario por cuenta; dejar fuera los casos sin objetivo de SLA |

### Paquete B — Pantallas con una consulta por renglón (N+1)
| # | Pantalla | Hoy | Arreglo |
|---|---|---|---|
| B1 | Casos › Tablero (100) y Lista | ~7 consultas por caso, 400–700 por carga | Precargar en `CaseTicketsController#index` todo lo que usa `ticket_json` (tipo con campos y columnas, contacto, conversación, servicio, categoría, motivos, solicitante, artículo, partidas); guardar `case_type_json` por tipo; visitas de órdenes de trabajo en lote. **El controlador es legado con avisos de rubocop: sacar la lógica a un servicio** |
| B2 | Inicio › Cómo voy (`UsageRules::Audit`) | 2 conteos por regla y por persona; ~700 con 50 usuarios | Un `GROUP BY assignee_id` por regla, con `COUNT(*) FILTER (WHERE …)` |
| B3 | Conversaciones (parte de Kontrolya) | `Conversations::AiAttendant.for` y no leídos internos, 2–4 consultas por fila | `AiAttendant.for_many(ids)` y conteo con `GROUP BY` |
| B4 | Tareas (bandeja) | Carga **todas** las pendientes y reuniones para mostrar 25 | UNION en SQL con ORDER/LIMIT, o traer `page*25` de cada fuente; participantes precargados |
| B5 | Chat interno: `GET internal_channel` | Escribe (DELETE/INSERT) en cada pestaña que se abre; ~100 operaciones con 50 usuarios; carrera `RecordNotUnique` | Que el GET solo lea; `InternalChannel::Setup` solo cuando cambian los miembros (callbacks o job) |
| B6 | Agenda | `participants.rb:78` pierde la precarga; organizador sin `includes` | Usar la asociación cargada y agregar `:organizer` |
| B7 | Mi capacitación (Board) | `Academy::Practice#contact` no memoriza el `nil`, así que repite ×14 una búsqueda JSON en contactos | `defined?(@contact)` |
| B8 | Mi negocio (82 consultas) y Dinero en juego (37) | Consultas fijas, pero pesadas | `Rails.cache` de 5–15 min por cuenta y filtros; `pipeline_builder.rb:156`: subconsulta en lugar de un IN con todos los ids |

### Paquete C — Código que conviene acotar
- `Access::Grant#contacts` (`grant.rb:140`) y `Kanban::FunnelMetrics` (`funnel_metrics.rb:38`) consultan sin cuenta: agregar `account_id`.
- Subconsultas sin cuenta en `case_tickets_controller.rb:1528/1555` y en `work_order_builder.rb:111`.
- Búsqueda de casos con `ILIKE '%q%'`: índice trigram en `case_tickets (folio, title)`.
- Índices de menor prioridad:
  - `calls (conversation_id/contact_id/inbox_id)`;
  - las 3 FK de `case_tasks` hacia columnas de etapa;
  - `case_tasks (due_at) WHERE status=0 AND audience=2`;
  - FK de `case_meetings` hacia users.

### Pendiente si sube la latencia — Sidekiq aparte para tareas programadas
- Producción tiene 20 hilos y Andrés no lo ve necesario por ahora (2026-12-04). Se quitó del PR.
- **Cuándo hacerlo:** si en `/monitoring/sidekiq` › Colas la latencia de `scheduled_jobs` llega a varios minutos, sobre todo con campañas grandes.
- **Cómo:** un segundo proceso del mismo Sidekiq, `bundle exec sidekiq -C config/sidekiq.yml -q scheduled_jobs -c 5`, como apoyo además de los 20 hilos. Es un servicio de systemd igual a `chatwoot-worker.1.service` con ese comando.
- **Cuesta** ~300–500 MB de memoria y ~5 conexiones más a la base.
- **Por qué:** las colas se atienden en orden estricto y `scheduled_jobs` va casi al final. Si hay más trabajos esperando arriba que hilos, las tareas programadas esperan.

### Paquete D — Errores encontrados de paso
- `TrackingCampaigns::ProspectScoreJob:12` filtra `status: 'completed'`, que no existe, así que recalcula todas las campañas. Arreglo: `where(status: %w[running paused])`.
- `Contracts::DailyJob:8`: la memoria de capacidades guarda por `account.id` y busca por el objeto, así que nunca acierta.
- `Accounts::UnconfirmedCleanupJob`: limitar a `created_at > 8.days.ago`.

### Paquete E — Parte 2 del estudio: prueba de carga
- **Datos de producción que se necesitan:** núcleos, memoria, si la base está aparte, procesos de web y Sidekiq, cuentas y usuarios de hoy y los que se esperan en un año.
- **Copia con datos falsos** realistas, por ejemplo 100 cuentas × 10 usuarios con meses de conversaciones, casos y tareas.
- **Simulación** de usuarios usando las pantallas principales mientras corren los cron; medir tiempos, uso de la base y cola de Sidekiq.
- **Resultado esperado:** «aguantamos ~N usuarios al mismo tiempo; lo primero que se rompe es X».

## Orden sugerido para mañana
1. **D** (errores chicos).
2. **A2 y A1** (Google y recordatorios en serie).
3. **B5** (escrituras en cada pestaña).
4. **B1 y B2** (Casos y Cómo voy).
5. Lo demás de A y B.
6. **C.**

E cuando lleguen los datos de producción.
