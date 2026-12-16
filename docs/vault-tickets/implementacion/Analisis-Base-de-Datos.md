# Análisis de la base de datos de Kontrolya

Fecha: 2026-12-16 · Rama: `15dic_2` · Fuente: `db/schema.rb` (versión 2026_12_17_100000), `db/migrate/`, `app/models/`, `app/services/`.
Solo se leyó el código: no se consultó la base ni se corrieron pruebas. Lo que dice «por confirmar» necesita una prueba o una consulta para estar seguro.

---

## 1. Resumen para el dueño del producto

**Veredicto general: regular tirando a bien.** La base no está «mal hecha»: es mejor que el promedio de un proyecto que creció por pedazos. Pero carga **dos deudas grandes** y varias medianas que conviene pagar antes de tener muchos clientes en productivo.

Lo que está **bien** (y no hay que tocar):
- **El dinero se guarda como debe** (`decimal`, nunca `float`) en todas las tablas nuevas. Los únicos `float` son de Chatwoot (coordenadas, SLA, reportes).
- **Las llaves foráneas** (las «amarras» que impiden datos huérfanos): 77 % de las relaciones nuevas las tienen (472 de 611), con regla clara de qué pasa al borrar (`nullify`/`cascade`). Chatwoot original casi no las usa; aquí se hizo mejor.
- **Separación por cuenta**: 241 de 247 tablas tienen `account_id`; las 6 que no lo tienen son hijas de otra tabla que sí (o globales a propósito, como `license_plans`). Los controladores buscan siempre dentro de `Current.account` y 40 modelos validan «no es de la cuenta».
- **Fotos de precio en cotizaciones** (`quotes.payment_term_name`, `general_condition_text`, `quote_items.withholdings`): guardar una copia al momento de cotizar es correcto, no es redundancia.
- **Índices únicos parciales bien pensados** (una sola dirección de facturación, una sola sesión activa por conversación, un solo tablero por omisión).
- **Contacto en varias organizaciones** (`contacts.organization_id` = principal + `contact_organizations` = las demás, con validación de que no se repita): diseño correcto.
- **Academia**: el contenido vive en YAML y el avance en `academy_progresses` con llave única `(account_id, user_id, module_key, step_key)`. Correcto.

Las **dos deudas grandes**:
1. **Dos sistemas paralelos de ventas** (CRM Zeus `crm_*` y Kontrolya): organizaciones, cotizaciones, artículos, impuestos, unidades y condiciones de pago existen dos veces. Un mismo dato puede capturarse en un lado y no verse en el otro.
2. **Tablas «todo en uno»**: `case_tickets` tiene **83 columnas** (ticket de soporte + oportunidad de venta + proyecto + orden de trabajo + visita + encuesta + técnico externo) y `contact_trackings` **58**. Funciona, pero cada función nueva se ha ido «pegando» ahí.

Y una deuda **mediana pero urgente** por los planes de licencia que siguen (P2): **los módulos y licencias de cada cuenta viven dentro de un JSON** (`accounts.custom_attributes['kontrolya']`), igual que los códigos de activación. Antes de ligar cuentas a planes conviene pasarlos a tablas.

### Calificación por área

| Área | Calificación | Por qué, en corto |
|---|---|---|
| Lo heredado de Chatwoot | Bien | Casi sin tocar; se le agregaron pocas columnas (contacts +7, account_users +5, canned_responses +9). |
| Casos / tickets | Regular | `case_tickets` de 83 columnas; el módulo más viejo y el que menos llaves foráneas tiene (`account_id`, `assignee_id`, `team_id`, `case_type_id` sin FK). |
| Tareas / agenda / citas | Bien-regular | Bien relacionadas; `case_meetings` (45 col.) ya mezcla cita, visita y reserva con anticipo. |
| Ventas / cotizaciones / catálogo | **Mal** (por la duplicación Zeus) | Dos juegos de tablas para lo mismo; tasas de impuesto en 3 lugares; moneda como texto y como catálogo. |
| Organizaciones / contactos | Bien-regular | Diseño multi-organización correcto; pero `organizations` y `crm_organizations` son casi la misma tabla. |
| Contratos / obligaciones / cobranza | Regular | Bien cada pieza, pero «lo que el cliente debe» vive en 4–5 tablas sin conexión (`receivables`, `client_payments`, `quote_milestones`, `payment_promises`, `contracts.next_charge_on`). |
| Campañas y seguimiento IA | Regular | `contact_trackings` de 58 columnas; dos motores de seguimiento y dos tablas de campañas. |
| Agentes IA / pruebas de agentes | Regular | Tres sistemas de pruebas de agentes; mucha configuración en JSON (aceptable para prompts, no para listas de IDs). |
| Módulos / licencias | Regular → riesgo | Licencias de módulos y códigos de activación dentro de JSON de la cuenta; `license_plans` ya es tabla pero no está ligada a cuentas. |
| Campo / rutas / reparto / viáticos | Bien-regular | Estructura clara; faltan índices y FKs (`route_visits`, `travel_expenses`, `delivery_runs`). |
| BI / encuestas / academia | Bien | Tablas claras; las encuestas usan polimórficas razonables. |
| Catálogo genérico `crm_lookups` | Regular | Bien para catálogos de solo nombre; abusado para «cobrador» y «lista de precios». |

---

## 2. Inventario

- **247 tablas** en total. **69 de Chatwoot** (heredadas) y **178 creadas por migraciones de 2026** (propias). 272 migraciones de 2026 contra 51 de 2023–2025.
- **488 llaves foráneas**, 141 con `on_delete: :cascade`, 178 con `:nullify`.
- **209 columnas JSON/JSONB o arreglo**; 160 de ellas en tablas propias.
- Solo **2 `check_constraint`** en toda la base (ningún estado de texto está restringido en la base).

### Tablas propias agrupadas por área (178)

| Área | Tablas |
|---|---|
| Casos / tickets (≈27) | case_tickets, case_types, case_type_columns, case_type_column_tasks, case_type_fields, case_categories, case_outcome_reasons, case_events, case_ticket_relations, case_ticket_conversations, case_rules, case_services, case_settings, case_sla_policies, case_ai_configs, case_folio_configs, case_folio_counters, case_portals, case_time_entries, case_work_logs, case_work_order_items, kanban_processes, kanban_type_processes, kanban_moves, task_outcomes, part_orders, document_requests |
| Tareas / agenda / citas (≈16) | case_tasks, case_task_client_entries, task_recurrences, task_reports, case_meetings, case_meeting_series, case_meeting_participants, appointment_types, appointment_type_hosts, booking_resources, booking_schedules, booking_waitlist_entries, user_calendar_integrations, events, event_attendees, event_capture_links |
| Ventas Kontrolya (≈19) | quotes, quote_items, quote_milestones, quote_formats, general_conditions, catalog_items, catalog_item_prices, catalog_item_components, catalog_categories, catalog_units, tax_rates, payment_terms, payment_term_installments, sales_budget_lines, inventory_units, unit_types, organizations, contact_organizations, organization_events |
| CRM Zeus `crm_*` (27) | crm_organizations, crm_organization_addresses, crm_organization_contacts, crm_quotes, crm_quote_items, crm_quote_item_taxes, crm_quote_taxes, crm_quote_series, crm_articles, crm_article_lines, crm_article_prices, crm_article_components, crm_article_taxes, crm_characteristics, crm_characteristic_values, crm_taxes, crm_units, crm_payment_terms, crm_payment_term_installments, crm_currencies, crm_lookups, crm_sellers, crm_warehouses, crm_settings, crm_countries, crm_states, crm_cities |
| Contratos / obligaciones / cobranza (≈16) | contracts, contract_types, obligation_types, obligation_assignments, client_obligations, client_deadlines, client_payments, client_files, client_portal_links, receivables, receivable_customers, receivable_events, receivable_imports, payment_claims, payment_promises, erp_collection_bots |
| Equipos / taller (≈6) | customer_assets, equipment_types, equipment_readings, equipment_receptions, maintenance_plans, (part_orders) |
| Campo / rutas / reparto / viáticos (≈8) | sales_routes, sales_route_stops, route_visits, delivery_runs, delivery_stops, travel_advances, travel_expenses, (customer_assets como vehículo) |
| Campañas y seguimiento (≈14) | tracking_campaigns, tracking_campaign_entries, tracking_campaign_clicks, tracking_deliveries, tracking_templates, tracking_template_versions, contact_trackings, ai_follow_ups, ai_follow_up_presets, prospect_lists, email_signatures, email_suppressions, whatsapp_templates, surveys (ver abajo) |
| Agentes IA y su prueba (≈22) | ready_agents, ready_agent_sessions, tracking_agent_briefs, tracking_assistant_sessions, tracking_test_cases, motor2_tests, motor2_reports, motor2_versions, agent_test_batches, agent_test_cases, agent_test_runs, agent_test_logs, ai_agent_attachments, published_prompts, published_prompt_files, knowledge_sources, knowledge_items, google_sheet_rows, canned_response_audits, canned_response_findings, canned_response_fixes, command_sessions |
| Dali / asistente (≈5) | assistant_threads, assistant_guide_gaps, account_blueprints, demo_imports, ai_usage_daily |
| Encuestas (4) | surveys, survey_triggers, survey_invitations, survey_responses |
| BI (6) | bi_dashboards, bi_indicators, bi_indicator_checks, bi_interventions, bi_requests, bi_snapshots |
| Accesos / licencias / academia (5) | access_roles, license_plans, license_plan_events, academy_progresses, drive_connections |
| Canales nuevos y llamadas (5) | channel_instagram, channel_internal, channel_tiktok, calls, external_db_connections / external_db_queries |

Uso: todas las tablas propias tienen modelo y se usan en código. No se encontraron tablas propias abandonadas. De Chatwoot, `custom_roles`, `applied_slas`, `sla_policies` son de la edición *enterprise* y aquí casi no se usan (es normal, no hay que quitarlas).

---

## 3. Los 15 problemas principales, ordenados por riesgo

Esfuerzo: chico (horas–1 día) · mediano (2–5 días) · grande (semanas). «Migración de datos» = hay que mover datos que ya existen, no solo cambiar la estructura.

### P1. Dos sistemas de ventas en paralelo (Zeus `crm_*` y Kontrolya) — riesgo ALTO
- **Qué pasa:** el mismo concepto existe dos veces:

  | Concepto | Kontrolya | Zeus |
  |---|---|---|
  | Organización | `organizations` (42 col.) | `crm_organizations` (35 col.) — mismos campos fiscales: `cfdi_use`, `sat_payment_form`, `credit_limit`, `respect_seller`, `suspended_on`, `customer_type_id`… |
  | Cotización | `quotes` / `quote_items` | `crm_quotes` / `crm_quote_items` / `crm_quote_taxes` / `crm_quote_item_taxes` |
  | Artículo | `catalog_items` (+ prices, components) | `crm_articles` (+ prices, components, taxes, lines) |
  | Impuesto | `tax_rates` | `crm_taxes` (misma forma: name, tipo, percent, is_default, active) |
  | Unidad | `catalog_units` | `crm_units` (y `unit_types`, que es otra cosa) |
  | Condición de pago | `payment_terms` + `payment_term_installments` | `crm_payment_terms` + `crm_payment_term_installments` — **columnas idénticas** |
  | Folio | `quotes.number` / `case_folio_*` | `crm_quote_series` |

  Además hay piezas de Zeus que ya usa Kontrolya (`crm_lookups`, `crm_currencies`, `crm_countries/states/cities`, `crm_organization_addresses`), así que no son dos mundos limpios sino entrelazados. Las pantallas de Zeus siguen vivas (`config/routes.rb:261–301`, `app/javascript/dashboard/api/crmQuotes.js`).
- **Por qué importa:** un cliente puede capturar una cotización en un lado y no verla en reportes, Dali, BI o el portal del otro. Cada arreglo (impuestos, moneda, distribuidor) hay que hacerlo dos veces. Ya se notó en la memoria del proyecto: «no quitar lo viejo de Zeus hasta hablar con Luis».
- **Propuesta:** decidir con Luis una fecha de corte. 1) Congelar la escritura en `crm_quotes`, `crm_articles`, `crm_organizations`, `crm_taxes`, `crm_units`, `crm_payment_terms`. 2) Script que pase lo que tenga datos a las tablas de Kontrolya (guardando `erp_id` para la sincronización). 3) Renombrar lo que se queda compartido a un nombre neutro (`crm_lookups` → `lookups`, `crm_currencies` → `currencies`, direcciones → `organization_addresses`). 4) Borrar las tablas `crm_*` duplicadas.
- **Esfuerzo:** grande. **Migración de datos:** sí (solo de las cuentas que usaron Zeus; contar primero cuántas filas hay — por confirmar).

### P2. Licencias de módulos y códigos de activación dentro de un JSON — riesgo ALTO (por lo que viene)
- **Qué pasa:** `accounts.custom_attributes['kontrolya']` guarda `sector`, `capabilities`, `modules` (`{ 'workshop' => { 'status', 'until', 'enabled', 'at' } }`), `module_codes` (lista de códigos con `digest`, `used_at`), `billable_item_id`, `hourly_cost` (`app/services/kontrolya/modules.rb:7–9`, `app/services/kontrolya/capabilities.rb:12`). En el mismo JSON de la cuenta viven también `plan_name`, `storage_bytes`, `onboarding_step`, `brand_tint`, `assistant_name`, `ai_voice`… Mientras tanto `license_plans` ya es tabla, pero no hay `accounts.license_plan_id`.
- **Por qué importa:** 1) Si dos personas cambian algo de la cuenta casi al mismo tiempo, una sobrescribe el JSON completo de la otra (se pierde un módulo prendido o un código usado). 2) No hay historial de quién prendió o venció qué. 3) Preguntas del Súper Admin como «¿qué cuentas tienen Taller vencido?» requieren leer el JSON de todas las cuentas. 4) `billable_item_id` es una llave a `catalog_items` sin amarra: si se borra el artículo queda apuntando a nada.
- **Propuesta (antes de P2 de licencias):** tablas `account_modules (account_id, module_key, status, until, enabled, source, updated_by_id)` con único `(account_id, module_key)`, `module_activation_codes (digest, module_key, until, used_at, account_id)` y columna `accounts.license_plan_id` + `accounts.license_until`. Pasar `billable_item_id`/`hourly_cost` a `case_settings` (que ya es la tabla de ajustes por cuenta).
- **Esfuerzo:** mediano. **Migración de datos:** sí, sencilla (leer el JSON y crear filas).

### P3. Borrar una cuenta probablemente falla (o deja basura) — riesgo MEDIO-ALTO, por confirmar
- **Qué pasa:** 101 llaves foráneas a `accounts` no dicen qué hacer al borrar (`on_delete` vacío = «prohíbe borrar»). El borrado depende de que `Account` tenga un `has_many … dependent:` por cada tabla. Hay tablas con FK a `accounts` sin `has_many` en `Account` ni en sus concerns, por ejemplo `email_suppressions`, `prospect_lists`, `motor2_tests`, `agent_test_batches`. Y otras sin FK ni `has_many` que quedarían huérfanas: `academy_progresses`, `case_folio_configs`, `case_ticket_relations`, `google_sheet_rows`, `kanban_moves`, `channel_internal`, `channel_tiktok`.
- **Por qué importa:** `Accounts::UnconfirmedCleanupJob` (`app/jobs/accounts/unconfirmed_cleanup_job.rb:43`) y el Súper Admin borran cuentas con `account.destroy!`. Con una cuenta vacía funciona; con una cuenta que usó campañas o el probador, lo esperado es un error de llave foránea y la cuenta queda a medio borrar.
- **Propuesta:** 1) Una prueba (spec) que llene una cuenta con una fila de cada tabla y la borre. 2) En las tablas propias, cambiar las FK de `account_id` a `on_delete: :cascade` (la base borra sola lo de la cuenta). 3) Agregar FK a las que no tienen.
- **Esfuerzo:** chico-mediano. **Migración de datos:** no (solo limpiar huérfanos si aparecen).

### P4. `case_tickets` con 83 columnas para 4 clases de caso — riesgo MEDIO
- **Qué pasa:** `case_types.case_class` = soporte / comercial / orden de trabajo / proyecto, pero todo cae en la misma fila: ITIL (`impact`, `urgency`, `escalation_level`, `closure_type`, `kb_article_id`), oportunidad (`amount`, `currency`, `probability`, `expected_close_at`, `outcome*`, `postpone*`), orden de trabajo (`received_by`, `conformity_note`, `conformity_signature`, `report_token`, `on_site`, `work_address`), proyecto (`project_start_on`, `project_due_on`, `budget_hours`, `budget_amount`, `progress`), visita (`visit_response` jsonb), encuesta (`csat_*`, `survey_requested_at`), técnico externo (`external_technician` jsonb, `external_token*`). Además `metadata` y `custom_attributes` jsonb, 30 índices.
- **Por qué importa:** más difícil de entender y de mantener; cada función nueva agrega columnas aquí; las columnas no aplican a la mayoría de las filas; el riesgo de que Dali/BI lean un campo que no corresponde a la clase del caso.
- **Propuesta:** no es urgente partirla. Regla desde hoy: **lo nuevo de una sola clase va a una tabla satélite 1-a-1** (`case_opportunity_details`, `case_work_order_details`, `case_project_details`). Mover lo existente solo cuando se toque esa clase.
- **Esfuerzo:** grande si se parte todo; chico si solo se adopta la regla. **Migración de datos:** sí, si se parte.

### P5. Listas de IDs guardadas en arreglos o JSON (relaciones sin amarra) — riesgo MEDIO
- **Qué pasa:** relaciones de muchos-a-muchos guardadas como lista dentro de una columna:
  `ready_agents.inbox_ids[]`, `tracking_templates.attend_inbox_ids[]`, `tracking_templates.calendar_integration_ids`, `tracking_templates.booking_calendar_ids`, `contact_trackings.calendar_integration_ids`, `kanban_type_processes.entry_inbox_ids`, `catalog_items.withholding_rate_ids[]` y `extra_tax_rate_ids[]`, `appointment_types.catalog_item_ids` y `resource_ids`, `appointment_type_hosts.catalog_item_ids`, `bi_dashboards.access_role_ids`, `case_settings.business_summary_user_ids[]`, `canned_response_fixes.source_ids`. Y un caso de llave escondida: `case_tickets.metadata['meeting_id']` (`app/services/contact_trackings/service_requests/registry.rb:97,181`), cuando `case_meetings.case_ticket_id` ya hace esa relación.
- **Por qué importa:** si se borra una bandeja, un impuesto o un rol, la lista sigue apuntando a un ID que ya no existe (nadie avisa). Preguntar al revés («¿qué agentes atienden esta bandeja?», «¿qué artículos llevan esta retención?») obliga a revisar todas las filas.
- **Propuesta:** tablas de unión para las tres que más importan: `ready_agent_inboxes`, `catalog_item_tax_rates (catalog_item_id, tax_rate_id, role: extra|withholding)` y `appointment_type_services`. Las demás pueden quedarse mientras se limpien al borrar el padre. Quitar `metadata['meeting_id']` y usar `case_meetings`.
- **Esfuerzo:** mediano. **Migración de datos:** sí, sencilla.

### P6. Módulo de casos (el más viejo) sin llaves foráneas en sus columnas principales — riesgo MEDIO
- **Qué pasa:** `case_tickets.account_id`, `assignee_id`, `team_id`, `case_type_id`, `category_id`, `affected_service_id`, `kb_article_id`; `case_types.account_id`; `case_events.case_ticket_id`/`account_id`; `case_ticket_relations.*`; `case_rules`, `case_services`, `case_sla_policies`, `case_folio_*` — sin FK. Lo mismo en tablas posteriores: `calls` (todas), `travel_advances`/`travel_expenses` (todas sus llaves a usuarios/contactos), `route_visits`, `sales_routes.user_id`, `receivable_*`, `survey_invitations`/`survey_responses`, `client_payments`, `client_deadlines`, `whatsapp_templates`, `external_db_*`, `kanban_moves`. En total 139 de 611 relaciones propias sin FK.
- **Por qué importa:** la base acepta un caso con un `case_type_id` que no existe o de otra cuenta; al borrar un usuario o un tipo de caso quedan filas apuntando a nada.
- **Propuesta:** primero contar huérfanos con una consulta por columna; luego `add_foreign_key … validate: false` y `validate_foreign_key` tras limpiar. Empezar por `case_tickets` y `case_events`.
- **Esfuerzo:** chico-mediano. **Migración de datos:** solo limpieza de huérfanos (por confirmar cuántos hay).

### P7. Tablas casi iguales que deberían ser una — riesgo MEDIO
- `equipment_types` y `unit_types`: misma forma (`name, plural, identifier_label, fields jsonb, preset, position, active`); uno para equipos del cliente, otro para unidades en venta.
- `customer_assets` e `inventory_units`: «una cosa física con tipo, identificador y campos libres»; una es del cliente, otra está a la venta.
- `tax_rates` y `crm_taxes`; `catalog_units` y `crm_units`; `payment_terms` y `crm_payment_terms` (ver P1).
- Ajustes «por omisión» repetidos: `case_settings.default_tax_percent` contra `tax_rates.is_default`; `case_settings.default_currency` (texto `MXN`) contra `crm_currencies.is_default`; `case_settings` contra `crm_settings` contra `accounts.custom_attributes` (tres lugares para ajustes de la cuenta).
- **Por qué importa:** el mismo «valor por omisión» puede decir dos cosas distintas; Dali y el Constructor necesitan saber cuál manda.
- **Propuesta:** dejar `tax_rates.is_default` y `currencies.is_default` como única fuente y quitar las columnas de `case_settings`. Juntar `equipment_types`/`unit_types` en `asset_types (purpose: equipment|inventory)` solo si se vuelve a tocar (no urge).
- **Esfuerzo:** mediano. **Migración de datos:** sí, chica.

### P8. Moneda guardada de dos formas — riesgo MEDIO
- **Qué pasa:** texto de 3 letras en `quotes.currency`, `catalog_items.currency`, `contracts.currency`, `case_tickets.currency`, `client_payments`, `receivables`, `inventory_units`, `travel_*`, `sales_budget_lines`, `license_plans`; y llave a catálogo en `organizations.currency_id`, `catalog_items.currency_id`, `catalog_item_prices.currency_id`. `catalog_items` tiene **las dos** (`currency` y `currency_id`, se copian en `app/models/concerns/catalog_item_zeus.rb:105`). `quotes.exchange_rates` jsonb guarda los tipos de cambio usados (eso sí es foto correcta).
- **Por qué importa:** si alguien renombra o desactiva una moneda del catálogo, los textos no cambian; reportes por moneda pueden no cuadrar.
- **Propuesta:** criterio único: **el código ISO de 3 letras como texto en todas partes** (es estable y es lo que usan los bancos) y el catálogo solo para nombre/símbolo/tipo de cambio, ligado por `iso_code`. Quitar `catalog_items.currency_id`.
- **Esfuerzo:** chico-mediano. **Migración de datos:** chica.

### P9. Índices faltantes en columnas de filtro o con FK — riesgo MEDIO (rendimiento)
- 111 columnas `*_id` propias sin índice útil. Las que más importan (se filtran o se borran por ellas):
  `case_tasks.team_id`, `case_tickets.team_id`, `case_tasks.case_type_column_id`, `route_visits.sales_route_id` y `contact_id`, `sales_route_stops.contact_id`, `survey_invitations.case_ticket_id` y `organization_id`, `survey_responses.case_ticket_id`, `receivable_customers.organization_id`, `part_orders.quote_id`, `travel_expenses.organization_id`, `payment_claims.conversation_id`, `payment_promises.conversation_id`, `calls.inbox_id`, `delivery_runs.driver_id`, `client_obligations.reminder_task_id`, `quote_items.tax_rate_id`, `organizations.currency_id` y los 6 `*_id` a `crm_lookups`.
- **Por qué importa:** cuando una FK con `nullify`/`cascade` no tiene índice, borrar un contacto o un usuario obliga a la base a revisar la tabla completa. Con pocos datos no se nota; con miles, sí.
- Al revés hay ~90 índices **redundantes** (p. ej. `quotes[account_id]` sobra porque existe `quotes[account_id, status]`; `case_tasks[case_ticket_id]` sobra por `[case_ticket_id, position]`; `knowledge_sources[account_id, source_type]` no único repetido). Costo bajo (solo hacen más lenta la escritura); limpiar sin prisa.
- **Esfuerzo:** chico. **Migración de datos:** no (usar `algorithm: :concurrently` en productivo).

### P10. `contact_trackings` con 58 columnas — riesgo MEDIO
- **Qué pasa:** un seguimiento guarda: intentos y reintentos, cita (`appointment_*`, 6 columnas), calificación de prospecto (`prospect_stage`, `prospect_exit`, `prospect_score`, `prospect_score_parts`, `prospect_signals`, `prospect_decision_maker`), traspaso a humano (`handoff_*`, 6 columnas), A/B de asunto, estado del motor 2 (`motor2_state` jsonb), contrato (`contract_id`) y copias de la plantilla (`whatsapp_templates` json, `keyword_actions`, `calendar_integration_ids`). Tipos viejos: `quote_id` y `tracking_template_id` son `integer` (el resto del sistema usa `bigint`) y no tienen FK.
- **Propuesta:** igual que P4: regla de satélite para lo nuevo (`contact_tracking_handoffs`, `prospect_qualifications`). Pasar `quote_id`/`tracking_template_id` a `bigint` con FK.
- **Esfuerzo:** chico (tipos/FK) a grande (partir). **Migración de datos:** sí, si se parte.

### P11. Varias piezas que hacen lo mismo en agentes y campañas — riesgo MEDIO-BAJO
- Pruebas de agentes en **tres** sistemas: `agent_test_*` (4 tablas), `motor2_tests`/`motor2_reports`, `tracking_test_cases`.
- Seguimiento en **dos** motores: `contact_trackings` (con plantillas) y `ai_follow_ups`.
- Campañas en **dos** tablas: `campaigns` (Chatwoot) y `tracking_campaigns`.
- Plantillas de WhatsApp en **tres** lugares: `channel_whatsapp.message_templates` (Chatwoot), tabla `whatsapp_templates` y la lista `tracking_templates.whatsapp_templates` (json, también copiada en cada `contact_trackings.whatsapp_templates`).
- **Por qué importa:** más código que mantener y confusión sobre cuál es la buena. Todas se usan hoy (se verificó), así que no se puede quitar nada sin decidir.
- **Propuesta:** decidir cuál sobrevive en cada par; dejar de crear filas en el otro; borrarlo en 1–2 versiones. Las plantillas de WhatsApp deberían referirse por `whatsapp_template_id` en lugar de copiarse.
- **Esfuerzo:** mediano por par. **Migración de datos:** según el caso.

### P12. Datos de sistema en campos que el usuario puede editar — riesgo MEDIO-BAJO
- **Qué pasa:** un contacto es chofer si `contacts.custom_attributes['puesto'] = 'chofer'` (`app/services/route_sales/fleet.rb:8,31,71`). Los atributos personalizados se editan desde la pantalla del contacto. La temperatura del prospecto también va a `custom_attributes['temperatura_prospecto']` y la calificación a `additional_attributes['calificacion']` con llaves en español (`agente`, `fecha`, `temperatura`, `respuestas`) — `app/services/motor2/prospect_record.rb:5–20`.
- **Por qué importa:** si alguien cambia «chofer» por «Chofer» o borra el atributo, el contacto desaparece de la flotilla sin aviso.
- **Propuesta:** el «puesto» de chofer como `contact_organizations.role` o una columna booleana `contacts.is_driver`. La temperatura puede quedarse como atributo (es para filtrar), pero la fuente de verdad es `contact_trackings.prospect_*`.
- **Esfuerzo:** chico. **Migración de datos:** chica.

### P13. Catálogo genérico `crm_lookups` usado para cosas que no son «solo un nombre» — riesgo BAJO-MEDIO
- **Qué hay:** `crm_lookups(kind, name, position, is_default, active)` con 9 tipos: customer_type, rating, industry, origin, zone, collector, price_list, line_group, file_category (`app/models/crm_lookup.rb:36`). Lo usan `organizations` (6 llaves), `quotes.price_list_id`, `account_users.price_list_id`, `catalog_item_prices`, `client_files.category_id`, `crm_article_lines.group_id`.
- **Lo bueno:** para listas de solo nombre (tipo de cliente, giro, origen, zona, calificación) el patrón es correcto: evita 5 tablas iguales, tiene único `(account_id, kind, lower(name))` y no se borran si se usan.
- **El abuso:**
  1. `collector` (cobrador) es una **persona**: debería ser un usuario o vendedor, no un nombre suelto (y `receivable_customers.collector_id` apunta a otra cosa — por confirmar a qué).
  2. `price_list` (lista de precios) **va a necesitar** moneda, vigencia y distribuidores; ya se le agregó `for_distributors` solo para esto. Debería ser su propia tabla `price_lists`.
  3. La base no impide que `organizations.zone_id` apunte a una fila de tipo «lista de precios»: la FK no sabe del `kind` (solo lo valida el modelo, si lo valida — por confirmar).
  4. Criterio disparejo: otras listas iguales viven en tablas propias (`case_categories`, `catalog_categories`, `case_outcome_reasons`, `obligation_types`, `contract_types`).
- **Propuesta:** sacar `price_list` a tabla `price_lists`; `collector` a `users`; dejar el resto. Regla: va a `lookups` solo si es nombre + orden + activo, sin campos propios.
- **Esfuerzo:** mediano. **Migración de datos:** sí (price_list).

### P14. «Lo que el cliente debe» repartido en varias tablas — riesgo BAJO-MEDIO, por confirmar intención
- `receivables` (cartera importada del ERP), `client_payments` (pagos por reportar en el portal), `quote_milestones` (pagos parciales de una cotización, con `receivable_id`), `payment_promises` / `payment_claims` (lo que dice el cliente en la conversación), `contracts.next_charge_on` / `last_paid_on`. Además `receivable_customers` repite nombre, RFC, teléfono y correo de `organizations` (es la foto del ERP, con `organization_id` y `link_status`: aceptable como tabla de importación).
- **Por qué importa:** no hay una respuesta única a «¿cuánto me debe este cliente?». BI y Dali tendrán que sumar de varios lados.
- **Propuesta:** no juntar tablas; crear una **vista** `customer_balances` que una las fuentes por organización. Documentar cuál manda cuando chocan.
- **Esfuerzo:** chico-mediano. **Migración de datos:** no.

### P15. Tipos y nombres inconsistentes — riesgo BAJO
- `integer` donde todo es `bigint`: `contact_trackings.quote_id`, `contact_trackings.tracking_template_id`, `crm_quotes.contact_id`, `crm_organization_contacts.contact_id`, `knowledge_items.source_id`, `tracking_templates.kbase_hook_id`, `canned_response_*.account_id`, `channel_instagram/internal/tiktok.account_id`.
- `json` en lugar de `jsonb`: `tracking_templates.whatsapp_templates`, `tracking_templates.tags`, `contact_trackings.whatsapp_templates`.
- Estados: 42 como número (`enum` de Rails) y 81 como texto, sin criterio claro (p. ej. `case_meetings.status` número pero `deposit_status` y `confirmation_status` texto en la misma tabla). Ningún estado de texto tiene `check_constraint`: un error de escritura (`"actve"`) entra sin problema.
- Llaves en español dentro de JSON: `case_tickets.metadata['oferta' | 'estado' | 'servicio' | 'meeting_id']`; los nombres de columnas sí están en inglés (bien), salvo términos fiscales mexicanos (`rfc`, `cfdi_use`, `sat_code`, `folio`), que es correcto mantener.
- Fechas de migraciones adelantadas (la última es 2026-12-17, hoy es 2026-12-16): no rompe nada, pero al traer actualizaciones de Chatwoot el orden puede confundir.
- **Propuesta:** regla para lo nuevo: `bigint` + FK siempre, `jsonb` siempre, estados como texto + `check_constraint` (más legible en la base y en BI), llaves de JSON en inglés. Corregir los `integer`/`json` existentes en una sola migración.
- **Esfuerzo:** chico. **Migración de datos:** no (cambio de tipo).

---

## 4. Revisión por tema (detalle)

### 4.1 Redundancia (el mismo dato en dos lugares)

| Dónde | Qué se repite | ¿Problema? |
|---|---|---|
| `catalog_items.category` / `catalog_category_id` | La ruta de la categoría se copia como texto | Aceptable: se mantiene al día por `CatalogCategory#sync_items` (`app/models/catalog_category.rb:40,67`) |
| `catalog_items.unit` / `catalog_unit_id` | Abreviatura copiada | Aceptable: `CatalogUnit#sync_items` (`app/models/catalog_unit.rb:39,66`) |
| `catalog_items.currency` / `currency_id` | Código copiado | Sí: `CrmCurrency` no sincroniza al cambiar (ver P8) |
| `catalog_items.price` / `catalog_item_prices` (lista por omisión) | Precio en dos lugares | Aceptable: `sync_default_list_price` (`app/models/catalog_item.rb:88`) |
| `organizations` / `crm_organizations` | Ficha completa | Sí (P1) |
| `case_settings.default_tax_percent` / `tax_rates.is_default` | Impuesto por omisión | Sí (P7) |
| `case_settings.default_currency` / `crm_currencies.is_default` | Moneda por omisión | Sí (P7) |
| `case_tickets.metadata['meeting_id']` / `case_meetings.case_ticket_id` | Relación caso–cita | Sí (P5) |
| `contact_trackings.whatsapp_templates` / `tracking_templates.whatsapp_templates` / `whatsapp_templates` | Plantillas copiadas | Sí (P11) |
| `organization_id` en `case_tasks`, `case_meetings`, `quotes`, `contracts`, `customer_assets`… junto a `contact_id` | La organización «se podría sacar del contacto» | **No es problema**: es a propósito (registros de la organización sin contacto) y se reacomoda en `Contact#adopt_unlinked_records` |
| `quotes.payment_term_name`, `general_condition_text`, `quote_items.*` | Copia al cotizar | **Correcto** (foto histórica) |
| `receivable_customers` (nombre, RFC, teléfono) | Repite organización | Aceptable: es la foto del ERP |
| Contadores: `knowledge_sources.sync_jobs_pending`, `published_prompts.downloads_count`, `case_tickets.reopen_count`, `task_recurrences.generated_count` | Contadores guardados | Aceptables, pocos y con uso claro |

### 4.2 Campos que deberían ser tablas
- Ya listados: licencias y códigos (P2), listas de IDs (P5), lista de precios en `crm_lookups` (P13), chofer en atributo (P12).
- `contracts.included` (lo incluido en el contrato) y `contract_types.custom_fields`: hoy JSON normalizado por `Contracts::Included`. Si se va a reportar «consumo de lo incluido», conviene tabla `contract_inclusions`; si no, puede quedarse.
- `tracking_campaigns.touches` (los toques por canal de una campaña) y `audience`: JSON aceptable mientras sean configuración; si se reporta «resultado por toque» se necesitará tabla (por confirmar).
- `case_meetings.attendee_emails` convive con la tabla `case_meeting_participants`: dos formas de guardar invitados (por confirmar si `attendee_emails` sigue en uso o es solo para Google).
- **JSON bien usado** (no cambiar): configuraciones de prompts (`published_prompts.settings`, `tracking_templates.motor2`), especificaciones de BI (`bi_indicators.spec`), respuestas de encuesta (`survey_responses.answers`), bitácoras (`case_events.payload`, `ai_follow_ups.log`), fotos de versión (`motor2_versions.snapshot`, `tracking_template_versions.snapshot`), tokens de integraciones.

### 4.3 Tablas que sobran o podrían ser campo
- No se encontraron tablas propias sin uso. Las candidatas a desaparecer son las duplicadas de Zeus (P1) y, tras decidir, uno de cada par de P11.
- `case_folio_configs` + `case_folio_counters` y `crm_quote_series`: dos sistemas de folio; con P1 queda uno.
- `ai_usage_daily` no tiene `created_at/updated_at` (es un acumulado por día, está bien así).

### 4.4 Relaciones e integridad
- Cobertura de FK en tablas propias: **472 de 611 (77 %)**. Ver P6 para las que faltan.
- Polimórficas: `survey_invitations/responses.source_type/source_id`, `academy_progresses.evidence_type/evidence_id`, `knowledge_items.source_type/source_id`. Uso razonable; no pueden llevar FK, así que hay que limpiar al borrar el origen (por confirmar que se haga).
- Cuentas cruzadas: las FK no impiden que una fila de la cuenta A apunte a una de la cuenta B; lo cuida el código (40 modelos con validación y controladores con `Current.account`). Es el estándar en Rails; aceptable.
- Borrado de cuenta: ver P3.
- Tablas sin `account_id`: `appointment_type_hosts`, `crm_characteristic_values`, `organization_events`, `published_prompt_files` (hijas, correcto) y `license_plans`, `license_plan_events` (globales, correcto).

### 4.5 Índices
Ver P9. Positivo: buen uso de índices compuestos que empiezan por `account_id` y de índices parciales (`WHERE internal_use`, `WHERE is_visit`, `WHERE for_billing`).

### 4.6 Nombres y tipos
Ver P15. Positivo: nombres de tablas y columnas en inglés y consistentes en el 95 %; dinero en `decimal`; fechas como `date`/`datetime` (ninguna fecha guardada como texto; los `time_zone`/`at_time` de texto son correctos).

---

## 5. Orden sugerido de trabajo

| # | Qué | Esfuerzo | Cuándo |
|---|---|---|---|
| 1 | Prueba de «borrar cuenta llena» + `on_delete: :cascade` en FKs de `account_id` propias (P3) | chico-mediano | Ya |
| 2 | Índices faltantes de la lista de P9 | chico | Ya |
| 3 | Tablas `account_modules`, `module_activation_codes`, `accounts.license_plan_id` (P2) | mediano | Antes de P2 de licencias |
| 4 | FKs del módulo de casos y tablas de campo, tras contar huérfanos (P6) | chico-mediano | Próximas 2 semanas |
| 5 | Corregir `integer`→`bigint`, `json`→`jsonb` (P15) y el chofer (P12) | chico | Junto con 4 |
| 6 | Tablas de unión: agentes↔bandejas, artículo↔impuestos (P5) | mediano | Próximo mes |
| 7 | Criterio único de moneda y de «por omisión» (P7, P8) | mediano | Próximo mes |
| 8 | Plan de retiro de Zeus con Luis (P1) | grande | Decidir fecha |
| 9 | Regla de tablas satélite para `case_tickets` y `contact_trackings` (P4, P10) | chico (regla) | Desde ya, para lo nuevo |
| 10 | Elegir uno en cada par duplicado de agentes/campañas (P11) y `price_lists` (P13) | mediano | Cuando se toque cada área |

### Reglas para lo que se construya de aquí en adelante
1. Toda relación es `bigint` + índice + FK con `on_delete` explícito; `account_id` con `cascade`.
2. Una lista de IDs de otra tabla nunca va en arreglo/JSON: tabla de unión.
3. Licencias, permisos y cualquier cosa que se cobre o audite: tabla, no JSON de la cuenta.
4. Un dato de una sola clase de caso o de seguimiento va a una tabla satélite, no a `case_tickets`/`contact_trackings`.
5. Antes de crear una tabla, buscar si ya existe una con la misma forma (impuestos, unidades, tipos de equipo).
6. Estados como texto con `check_constraint`; JSON siempre `jsonb` con llaves en inglés.

---

## Apéndice A. Cifras

| Dato | Valor |
|---|---|
| Tablas totales | 247 |
| Heredadas de Chatwoot | 69 |
| Propias (migraciones 2026) | 178 |
| Llaves foráneas | 488 (141 cascade, 178 nullify, 169 restrictivas) |
| FK a `accounts` sin `on_delete` | 101 |
| Relaciones `*_id` propias | 611, con FK 472 (77 %) |
| `*_id` propias sin índice útil | 111 |
| Índices redundantes (prefijo de otro) | ~138 en total (~95 en tablas propias) |
| Columnas JSON/arreglo | 209 (160 propias) |
| `check_constraint` | 2 |
| Columnas `float` en tablas propias | 1 (`canned_response_findings.similarity`, correcto: es una medida, no dinero) |
| Tablas más anchas | `case_tickets` 83, `contact_trackings` 58, `case_meetings` 45, `organizations` 42, `quotes` 42, `crm_quotes` 41 |

## Apéndice B. `*_id` propias sin índice (lista completa)
academy_progresses.evidence_id · account_blueprints.user_id · agent_test_logs.(conversation_id, message_id, motor2_report_id, agent_test_case_id) · bi_dashboards.user_id · bi_indicator_checks.account_id · bi_interventions.decided_by_id · bi_requests.user_id · booking_schedules.booking_resource_id · booking_waitlist_entries.user_id · calls.(inbox_id, accepted_by_agent_id) · case_events.actor_id · case_meeting_series.(organizer_id, cancelled_by_id) · case_meetings.(cancelled_by_id, held_by_id) · case_tasks.(case_type_column_task_id, case_type_column_id, team_id, documentation_for_column_id, completed_by_contact_id) · case_tickets.(team_id, outcome_reason_id, postpone_reason_id) · case_type_column_tasks.(assignee_id, team_id) · case_work_order_items.account_id · catalog_items.(created_by_id, updated_by_id) · client_deadlines.user_id · client_files.(blob_id, category_id, user_id, sender_contact_id) · client_obligations.(done_by_id, reminder_task_id) · client_payments.(user_id, confirmed_by_id) · client_portal_links.created_by_id · contact_trackings.(quote_id, appointment_calendar_id) · customer_assets.default_driver_id · delivery_runs.(customer_asset_id, driver_id, settled_by_id, created_by_id) · document_requests.user_id · drive_connections.user_id · email_signatures.created_by_id · erp_collection_bots.(external_db_connection_id, external_db_query_id, inbox_id) · inventory_units.(cover_photo_id, created_by_id) · kanban_moves.(from_process_id, to_process_id, user_id) · kanban_processes.convert_case_type_id · obligation_assignments.user_id · organizations.(currency_id, customer_type_id, rating_id, industry_id, origin_id, zone_id, collector_id, created_by_id, updated_by_id) · part_orders.(quote_id, delivery_task_id) · payment_claims.(conversation_id, message_id, reviewed_by_id) · payment_promises.conversation_id · prospect_lists.uploaded_by_id · quote_items.tax_rate_id · quote_milestones.receivable_id · quotes.route_visit_id · receivable_customers.(collector_id, organization_id) · receivable_events.(receivable_import_id, user_id) · receivable_imports.user_id · receivables.last_import_id · route_visits.(sales_route_id, contact_id, quote_id) · sales_budget_lines.created_by_id · sales_route_stops.contact_id · survey_invitations.(organization_id, case_ticket_id, evaluated_user_id) · survey_responses.(case_ticket_id, recovery_case_id) · tracking_campaign_clicks.contact_id · tracking_campaigns.(handoff_board_id, handoff_column_id) · tracking_template_versions.user_id · travel_advances.(settled_by_id, created_by_id) · travel_expenses.(recorded_by_id, customer_asset_id, organization_id, reviewed_by_id, reimbursed_by_id)

(Las de `created_by_id`/`updated_by_id`/`*_by_id` son de bajo impacto; priorizar las de filtro y las que tienen FK con `nullify`/`cascade`.)

## Apéndice C. Relaciones propias sin FK (principales)
case_tickets.(account_id, assignee_id, team_id, case_type_id, affected_service_id, category_id, kb_article_id) · case_types.account_id · case_events.(case_ticket_id, account_id, actor_id) · case_ticket_relations.(account_id, ticket_id, related_ticket_id) · case_categories.(account_id, parent_id) · case_rules/case_services/case_sla_policies/case_folio_configs/case_folio_counters.account_id · case_meetings.(case_meeting_series_id, appointment_type_id, booking_resource_id) · calls.(account_id, inbox_id, conversation_id, contact_id, message_id, accepted_by_agent_id) · client_payments.(organization_id, contact_id, user_id, confirmed_by_id) · client_deadlines.(account_id, organization_id, user_id) · client_obligations.(obligation_type_id, done_by_id, reminder_task_id) · contact_trackings.(quote_id, tracking_template_id) · document_requests.(organization_id, contact_id, user_id) · kanban_moves.(todas) · obligation_assignments.(organization_id, contact_id, user_id) · receivable_customers.(collector_id, organization_id, contact_id) · route_visits.(sales_route_id, user_id, contact_id, quote_id) · sales_routes.user_id · survey_invitations/survey_responses.(organization_id, case_ticket_id, evaluated_user_id, recovery_case_id) · travel_advances/travel_expenses.(user_id, contact_id, organization_id, travel_advance_id, *_by_id) · whatsapp_templates.(account_id, channel_whatsapp_id, created_by_id) · external_db_connections/queries.account_id · erp_collection_bots.(todas) · agent_test_cases/runs.agent_test_batch_id · academy_progresses.(account_id, user_id) · google_sheet_rows.(account_id, knowledge_source_id).

## Apéndice D. Método
- Se extrajeron tablas, columnas, índices y FKs de `db/schema.rb` con un script.
- «Propia» = la tabla se crea en una migración `db/migrate/2026*.rb`; «Chatwoot» = existía antes.
- Uso de cada tabla: búsqueda del nombre de clase y de tabla en `app/` y `lib/` (sin respaldos `_2026…`).
- Llaves en JSON: búsqueda de `custom_attributes[...]`, `metadata[...]`, `settings[...]` en el código.
- No se consultó la base: cantidades de filas, huérfanos existentes y si el borrado de cuenta falla quedan **por confirmar**.
