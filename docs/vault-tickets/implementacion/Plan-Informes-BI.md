# Plan — Tablero de control (BI del dueño en Kontrolya)

**Origen (2026-12-10):**
- Piden un módulo de BI: el dueño le pregunta a Dali, arma tableros, los guarda y los vuelve a consultar.
- La meta es que **el dueño no tenga que buscar otra plataforma** para lo que quiera saber de su negocio.
- Si un dato no lo tenemos, hay que construirlo para que **nunca se quede en «no hay el dato»**.

**Estado (2026-12-11, rama `10dic`, sin commit): BI0, BI1a y BI1 hechos.** Lo que sigue: BI2 (sistema administrativo), BI3 (reglas que actúan), BI4 y BI5. El análisis inicial se hizo con tres revisiones (inventario de datos, alcance a los sistemas administrativos, mercado).

### Hecho (2026-12-11)
- **Acomodo:** Constructor › Tableros en dos pasos («Tus tableros» y la edición: el tablero al centro, «Agregar indicador» a la derecha); «Lo principal», secciones propias (`bi_dashboards.sections`), arrastrar y soltar, tamaño por tarjeta (`bi_indicators.section`/`size`, `PATCH /control_boards/:id/layout`); en Informes «Lo rojo primero».
- **Dónde se arma (decisión del usuario):** Informes › Tableros de control es solo para ver y escoger («+ Nuevo tablero» y «Ajustar en el Constructor» llevan al Constructor). En Constructor › Tableros (`BoardWorkbench.vue`) la plantilla se abre como borrador, se quitan, agregan y ajustan indicadores y se crea hasta «Guardar tablero» (`POST /control_boards` con `indicators`); los tableros que ya existen se editan ahí: nombre, quién lo ve, metas, orden, quitar y borrar.
- **BI0:**
  - catálogo de 31 métricas en `config/kontrolya/bi_metrics.yml`, calculadas por `Bi::Query` y 9 conjuntos en `app/services/bi/datasets/` que llaman a los servicios de los informes (Sales::Actuals, el embudo, Quotes, Organizations, Reports::AttentionByUser/UnattendedList, Receivables::Overview, tareas, servicio, IA), con `Access::Grant`, «ver montos», moneda principal y uso interno; resultados en Redis 10 min;
  - `bi_snapshots` (job nocturno `Bi::SnapshotJob`); `quote_items.unit_cost` (del catálogo al cotizar, con el tipo de cambio de la partida; `rake bi:backfill_costs`); `ai_usage_daily` (lo suma `Kontrolya::AiUsage` con cada respuesta de OpenAI de `Cases::Ai::BaseService`; los Agentes a medida no pasan por ahí);
  - seguridad del sistema administrativo: contraseña cifrada (`rake external_db:encrypt_passwords`), `read_only` revisado (`ExternalDb::ReadOnlyGuard`), FIRST/TOP en la base, Firebird con tiempo límite, consola con la función `erp_connection` y, fuera del Administrador, solo consultas `ai_enabled`.
- **BI1a + BI1:**
  - módulo «Tablero de control» (`control_board`) y capacidad C-TABLERO;
  - tablas `bi_dashboards`, `bi_indicators` (control en el indicador; estados learning/active/informative), `bi_indicator_checks`, `bi_interventions` (avisar y proponer tarea), `bi_requests`;
  - Informes › Tableros de control (dashboard generado `Bi::Board::Layout`: semáforo por área, fijar/subir/bajar, filtro de periodo y vendedor, propuestas para aprobar, exportar a Excel `.xlsx`, vista de celular) y detalle por indicador (`Bi::Board::Detail`: tendencia de 12 periodos, contra el anterior y el año pasado, desgloses, «quién», cómo se calculó, bitácora, ajustar meta o regla);
  - semáforo `Bi::Controls::Evaluate` (meta fija, del presupuesto o sugerida con la historia, a la altura del periodo; tope para lo que conviene que baje; sin meta contra el anterior, el año pasado o tendencia), vigilancia `Bi::Controls::RunJob` cada hora (avisos `control_board_alert` y tareas propuestas; enfriamiento de 3 días; nada mientras aprende);
  - plantillas `config/kontrolya/bi_templates.yml`: Ventas y Cobranza (piloto), Atención, Servicio y operación, Clientes, El negocio en un vistazo;
  - Dali · Constructor › pestaña «Tableros de control» (`Bi::BuilderChat`: «¿qué quieres controlar?», prueba con datos reales, indicador en prueba editable, en pareja, guardar en tablero, plantillas, «Lo que pediste y no hay»);
  - Dali asistente: `bi_ask` (de base), `bi_search_metrics`, `bi_list_dashboards`, `bi_show_dashboard`, `bi_proposals`, `propose_bi_decision`, `bi_report_gap` (lo del sistema administrativo siempre C), `bi_add_indicator`;
  - Súper Administrador › Constructor: cómo usan el tablero (aperturas por semana, rojos con acción, propuestas aprobadas) y lo que piden sin dato;
  - guía `tablero_control` y pieza `control_board` del Constructor.

### Falta de BI1 (para después)
- Indicadores en cada pantalla (ficha del cliente, el caso) y la cascada a Mi día (pieza #7).
- Métricas de los módulos (taller, ruta, encuestas, agenda avanzada, contratos y horas) y piezas del ecosistema #1 (objeciones y temas), #2 (ROI por campaña), #3 (agente contra su costo) y #6 (tarjeta por persona) completas.
- Compartir por roles en la pantalla (el servidor ya lo soporta) y el nivel «Supervisor ve su equipo».
- Probar el piloto con 3–5 dueños.

## Lo decidido
- **(2026-12-10) El concepto es «Tablero de control».** Así se llama el módulo y así lo entiende el dueño.
- **(2026-12-10) Primero el control; el dashboard se genera solo.** Revisado a fondo en «Por qué primero el control»:
  - **El dueño arma solo el tablero de control.** Para cada indicador dice qué quiere controlar, su meta (si la tiene) y qué hacer en cada color 🟢🟡🔴 (avisar, proponer, o mandar a un agente o una automatización).
  - **Kontrolya genera el dashboard en automático:**
    - agrupa por área;
    - escoge la mejor gráfica para cada indicador;
    - genera un **detalle por indicador**;
    - lo deja listo para la compu y el celular.
  - **No hay diseñador libre de gráficas.** Solo se puede reordenar y fijar arriba.
  - Lo que sale de explorar con Dali se agrega al tablero con un botón: **sin meta** queda **informativo** (gris, sin semáforo) y **con meta** entra al control.
- **Se guardan en un solo apartado** y se consultan de dos formas:
  - **Informes › Tableros de control:** el apartado donde se van guardando. Ahí se abren, con su filtro de periodo y vendedor.
  - **Desde el celular:**
    - con **Dali** («¿cómo va mi tablero de ventas?», «¿qué está en rojo?»);
    - con la vista del tablero **adaptada a celular**: semáforos por área arriba y clic para bajar al detalle.
- **No hay un tercer Dali.** Cada parte hace lo suyo:
  - **Dali Constructor**, pestaña **Tableros**: el dueño (Administrador) platica qué quiere controlar, Dali arma los indicadores con meta y reglas, el dueño los prueba con datos reales y **guarda**.
  - **Informes › Tableros de control**: abrir los tableros ya guardados.
  - **Dali asistente**, también en el celular (`/dali`):
    - muestra los tableros guardados y sus semáforos;
    - contesta datos sueltos con las mismas métricas;
    - deja aprobar lo que propone una regla;
    - **no guarda**. Le dice al usuario: «para guardarlo, ármalo en el Constructor».
- **Dali no escribe SQL libre.** Traduce la pregunta a un pedido estructurado (métrica, cortes, filtros, periodo, gráfica) y el código hace la cuenta.
- **El sistema administrativo se copia a Kontrolya** con una sincronización. Ya no se consulta en vivo para los tableros.
- **Se guarda la pregunta, no el resultado.** El tablero siempre se ve al día y usa periodos relativos («este mes»).
- **Ningún número sin «cómo se calculó»:** métrica, filtros, periodo, fuente y fecha de la última sincronización.
- **(2026-12-10) Es un BI que actúa, no solo que informa.** Kontrolya vigila la operación con las mismas métricas. Cuando algo se sale de lo normal, dispara un agente, una acción o una automatización. La idea es que el dueño esté tranquilo porque «su agente vigila toda la empresa». Ver «Vigilancia».

## Por qué primero el control (análisis del 2026-12-10)
**Tres caminos posibles:**

| Camino | Cómo funciona | Para el dueño | Contra la competencia |
|---|---|---|---|
| A. Primero el dashboard (como Power BI o Metabase) | El dueño arma gráficas y después les agrega alertas | Tiene que diseñar y saber qué gráfica le sirve. Es la causa nº 1 de tableros abandonados | Competimos contra Power BI en su terreno |
| **B. Primero el control, el dashboard se genera** ✅ | Dice qué controlar, su meta y qué hacer; la vista sale sola | Contesta «¿cómo voy y qué hago?» | Nadie lo tiene unido a agentes que actúan |
| C. Solo platicar con Dali | Sin tablero; todo se pregunta | No ve el panorama de un vistazo y nadie vigila si no pregunta | Fácil de copiar; no da tranquilidad |

**Por qué B:**
- **Es como piensa el dueño.** No quiere analizar; quiere saber si va bien y qué hacer.
- **Ataca las causas de abandono:**
  - el tablero no contesta la siguiente pregunta;
  - no lleva a una acción;
  - hay que entrar a buscarlo.
- **Pone al centro lo que nos hace distintos:** el semáforo que dispara a un agente.
- **Una sola pieza (el indicador)** da la vista, el celular, los avisos y lo que contesta Dali. Es más sencillo de construir y mantener, y todo se ve igual.

**Lo que dice el mercado** (no hay datos independientes de adopción):
- **Tableau Pulse** se movió a «primero la métrica» con resúmenes, pero **siguió teniendo dashboards**.
- **Power BI** retiró los «Metric Sets» (nov-2025), pero **mantiene los Scorecards** (indicadores con meta y estado) como solución con soporte.
- Nadie apostó a «solo indicadores». Por eso el camino B lleva condiciones y válvulas de escape.

**Condiciones obligatorias del camino B:**
1. **Detalle automático por indicador.** Así se puede explorar sin diseñar. Incluye:
   - tendencia de 12 periodos;
   - comparativo contra el periodo anterior y contra el año pasado;
   - desglose por los cortes permitidos (vendedor, cliente, producto, zona…);
   - la lista del «quién»;
   - «cómo se calculó»;
   - la bitácora de lo que se hizo.
2. **Reglas que no necesitan meta y metas sugeridas.**
   - Las reglas contra el mes pasado, contra el año pasado y de tendencia funcionan sin meta.
   - La meta se sugiere con la historia («tu promedio de 12 semanas»).
   - Sin meta ni historia, el indicador queda informativo, en gris.
3. **Plantillas por giro desde el primer día.** Traen 6–8 indicadores con metas de arranque. Las primeras semanas van en estado **«aprendiendo»**, sin rojos falsos.

**Válvulas de escape:**
- **Dali** para lo que no esté en el tablero, con «agregar al tablero».
- **Exportar a Excel** y, más adelante, una **conexión para Power BI** para el analista o gerente que quiera su propio diseño. La meta de «no buscar otra plataforma» es para el **dueño**; al analista basta con dejarlo sacar los datos.
- **Indicadores en pareja** (por ejemplo, ventas y utilidad en la misma gráfica) para comparar dos cosas.

**Lo que no se hace:** un diseñador libre de gráficas. Es caro, nos pone a competir contra Power BI y es justo lo que el dueño no usa.

**Riesgos y cómo se cubren:**

| Riesgo | Cómo se cubre |
|---|---|
| «Quiero saber por qué» y no hay dónde explorar | Detalle automático + Dali + «agregar al tablero» |
| El dueño no sabe qué meta poner | Meta sugerida, reglas sin meta, indicador informativo |
| Cuenta nueva sin datos | Plantillas por giro y estado «aprendiendo» |
| Muchos rojos o falsas alarmas | Pocos indicadores, mínimo de datos, enfriamiento, «proponer» por omisión |
| Gerente o analista que quiere su diseño | Exportar o conectar a Power BI |
| Querer acomodarlo a su gusto | Reordenar y fijar arriba |

**Prueba con dueños reales antes de construir todo** (BI1 piloto):
- **Qué se prueba:** una versión chica, sin el sistema administrativo.
  - Tablero de control generado con la plantilla de **Ventas y Cobranza**, usando métricas que ya calculamos.
  - Detalle por indicador.
  - Avisos y propuestas.
  - Vista en el celular.
- **Con quién:** **3–5 dueños**, empezando por quien pidió el BI.
- **Qué se mide:**
  - cuántas veces lo abren por semana;
  - qué porcentaje de los rojos termina en una acción;
  - cuántas propuestas se aprueban;
  - qué le preguntan a Dali que no estaba en el tablero (eso dice qué agregar a las plantillas).
- **Qué se decide con eso:** si lo abren y aprueban acciones, se sigue con BI2. Si le preguntan mucho a Dali lo que no está, se ajustan las plantillas antes.

Fuentes de esta sección:
- Tableau Pulse: https://help.tableau.com/release-preview/online/en-us/pulse_intro.htm
- Power BI, retiro de Metric Sets: https://powerbi.microsoft.com/blog/deprecation-of-metric-sets-in-power-bi

## Por qué este camino (lo que dice el mercado)
- **Los líderes usan métricas definidas (capa semántica), no SQL libre.**
  - Looker (Gemini) y Power BI Copilot trabajan sobre su modelo «preparado para IA».
  - ThoughtSpot (Spotter) traduce la pregunta a «search tokens».
  - Tableau Pulse trabaja sobre métricas.
  - Metabase (Metabot) prefiere métricas, luego modelos y al final tablas.
- **La evidencia de exactitud:**
  - Spider 2.0, con bases reales de empresas: 5.7% al salir y ~40–53% en 2026.
  - data.world (Sequeda): GPT-4 directo sobre SQL acertó 16.7%, y 0% en los esquemas complejos.
  - dbt (2026, prueba del proveedor y muestra chica): 98–100% con capa semántica contra 84–90% con texto→SQL.
  - Estudio independiente de 2026: tener el documento de capa semántica sube de +17 a +23 puntos, y pesa más que el modelo de IA.
- **Nadie cierra bien el «no hay el dato».** Lo mejor del mercado:
  - Power BI avisa «calidad baja»;
  - ThoughtSpot junta los 👍/👎 para que el admin los revise.
  - **Nadie registra la demanda y la convierte en dato nuevo.** Esa es nuestra oportunidad.
- **México:** no hay conector oficial de BI para CONTPAQi, Aspel SAE ni Microsip. Todo es a medida o por ODBC con problemas. CONTPAQi Analiza es fiscal (CFDI), no comercial.
- **Por qué abandonan el BI:**
  - el tablero no contesta la siguiente pregunta;
  - no se confía en el número;
  - vive fuera del chat;
  - no lleva a ninguna acción.

  Por eso este plan pone rutinas por WhatsApp, «cómo se calculó» y bajar al detalle con acción.
- **Lo que piden los dueños:**
  - ventas contra el mes anterior, contra el año pasado y contra la meta;
  - utilidad y margen;
  - cartera vencida por antigüedad;
  - flujo de efectivo;
  - inventario: rotación, agotados y sin movimiento;
  - ventas por vendedor, cliente y producto;
  - cuentas por pagar.

## Lo que ya tenemos
**Métricas ya calculadas.** Se reusan, no se reescriben:

| Familia | Dónde |
|---|---|
| Lo ganado (fuente única, sin IVA, por trato) | `app/services/sales/actuals.rb` |
| Ventas para Dali (overview, breakdown, meta, ritmo) | `app/services/sales/insights.rb`, `insights_deals.rb`, `period.rb` |
| Presupuesto contra logrado | `app/services/sales/budget_report.rb` |
| Embudo, comprometido, estancadas, mes a mes | `app/builders/v2/reports/cases/pipeline_*` |
| Casos, órdenes de trabajo, proyectos, Resumen del negocio | `app/builders/v2/reports/cases/*` |
| Cotizaciones | `app/services/quotes/summary.rb` |
| Clientes (altas, conversión) | `app/services/organizations/metrics.rb` |
| Atención (mediana, por usuario, sin atender) | `app/services/reports/*`, `app/builders/v2/reports/*` |
| Cobranza (antigüedad, promesas) | `app/services/receivables/overview.rb`, `summary.rb` |
| Rentabilidad por cliente, horas cobrables | `app/services/profitability/report.rb`, `app/services/billable_hours/*` |
| Margen de compras, costo del taller interno | `app/services/purchases/orders.rb`, `app/services/workshop/internal_cost.rb` |
| Venta en ruta, viáticos | `app/services/route_sales/report.rb`, `app/services/travel_expenses/report.rb` |
| Agenda avanzada, encuestas, campañas | `app/services/booking/report.rb`, `app/services/surveys/report.rb`, `app/services/tracking_campaigns/campaign_funnel.rb` |

**Permisos centralizados.** El BI los usa tal cual:
- `app/services/access/grant.rb`: niveles none/own/view/all por área, y la acción `see_amounts`.
- `app/services/distributors.rb`: el Distribuidor no ve el costo.
- `CaseSetting#business_summary_visible_to?`: quién entra al Resumen del negocio.

**Reglas de dinero:**
- no se suman monedas distintas;
- las organizaciones de uso interno (`internal_use`) quedan fuera de ventas y cartera (`Account#internal_org_ids`).

**Gráficas:** el front ya tiene `chart.js` 2.9 con `vue-chartjs`.

**Sistema administrativo, hoy:**
- Hay conexión de solo lectura: Firebird y SQL Server, con SAE, Microsip, CONTPAQi y MyBusiness.
- Solo hay **6 consultas fijas** (5 en Microsip), todas de cobranza o de productos.
- MyBusiness y el tipo genérico no tienen ninguna consulta.
- Las consultas corren en vivo y síncronas: sin caché, conexión directa del servidor y Firebird sin tiempo límite.
- El tope de renglones se aplica después de traer todo.
- Del sistema solo se copian los catálogos de CONTPAQi, y a mano. La cartera entra por Excel/CSV.

## «Que nunca falte el dato»: los cuatro caminos
Cada pregunta termina en uno de estos caminos; **nunca en un «no hay»** a secas:

| Caso | Qué hace Kontrolya |
|---|---|
| **A. La métrica existe** | Responde con número, gráfica, tabla y «cómo se calculó». |
| **B. Los datos existen, pero no hay métrica** | Dali propone la fórmula sobre el modelo y la muestra marcada **«sin verificar»**. El Administrador la aprueba y queda como métrica de la empresa. |
| **C. El dato vive en el sistema administrativo y no lo traemos** | Dali dice exactamente qué falta, por ejemplo «compras de Microsip». Queda en el registro y se cubre ampliando la sincronización o con una consulta aprobada. |
| **D. Nadie lo captura** | El Constructor ofrece cómo empezar a tenerlo: un campo, un formulario, importar un Excel o conectar el sistema. Desde ese día ya hay dato. |

Cada B, C y D queda en el **registro de demanda** (`bi_requests`):
- lo ve el Administrador en el Constructor;
- lo vemos nosotros en el Súper Administrador, igual que «lo que piden y no tenemos» del Constructor (`crm_builder_reports`).

Con eso el modelo llega al 100% **por uso real**.

## Arquitectura
### 1. Modelo de negocio Kontrolya (capa de métricas)
**Dónde se definen:** en código. Un archivo `config/kontrolya/bi_metrics.yml`, más una clase por conjunto de datos en `app/services/bi/datasets/`.

**Qué trae cada métrica:**
- clave, nombre y sinónimos (para que Dali la encuentre);
- descripción y fórmula legible para «cómo se calculó»;
- unidad: dinero, cantidad, duración o porcentaje;
- si subir es bueno o malo;
- cortes permitidos: vendedor, equipo, cliente, organización, producto, línea, bandeja, etapa, tipo de caso, zona, origen;
- periodo y granularidad: día, semana, mes o trimestre;
- comparativos: contra el periodo anterior, contra el año pasado, contra la meta;
- área de permisos (`sales`, `service`, `conversations`, …) y si necesita `see_amounts`;
- capacidad o módulo que la prende. Si el módulo está apagado, la métrica no existe para esa cuenta;
- fuente: Kontrolya o el sistema administrativo.

**Cómo se calcula:**
- `Bi::Query.new(account, user, spec).run`. El `spec` es `{ metric, dimensions, filters, period, compare, limit }`.
- La clase del conjunto **llama a los servicios que ya existen**, por ejemplo `Sales::Actuals` o `Receivables::Overview`. Así el número es el mismo en el informe, en Dali y en el tablero.
- Los permisos se aplican siempre con `Access::Grant` (lo propio contra todo) y `see_amounts`.
- Se respeta la moneda (un total por moneda) y `internal_use`.

**Primeros conjuntos de datos (BI0):**
- Ventas: ganado, tratos, ticket promedio, tasa de cierre, ciclo.
- Embudo: abierto, ponderado, comprometido.
- Presupuesto.
- Cotizaciones.
- Clientes.
- Atención.
- Cobranza.
- Tareas y agenda.
- Campañas.
- Con su módulo prendido: taller, ruta, viáticos, encuestas, agenda avanzada, contratos y horas, rentabilidad.

### 2. Modelo administrativo (el sistema administrativo dentro de Kontrolya)
**Tablas propias y normalizadas**, una sola forma para todos los sistemas:

| Tabla | Qué guarda |
|---|---|
| `admin_documents` | Facturas, notas de crédito y pedidos: fecha, folio, cliente, vendedor, moneda, subtotal, impuestos, total, saldo, vencimiento, estado. |
| `admin_document_items` | Partidas: producto, cantidad, precio, **costo**, descuento e impuestos, para la utilidad. |
| `admin_payments` | Cobros y abonos aplicados a documentos. |
| `admin_stock` | Existencias por producto y almacén, con costo, en una foto por día. |
| `admin_purchases` / `admin_purchase_items` | Compras a proveedor. |
| `admin_payables` | Cuentas por pagar. |
| `admin_suppliers` | Proveedores. |

**Ligas con Kontrolya:** se reusan `erp_id` y `erp_synced_at`, que ya existen en `crm_articles`, `crm_organizations` y `catalog_items`.

**Mapeo por sistema**, en `app/services/admin_sync/readers/`:
- se reusa `Crm::Sync::Readers` y su `company_guard`;
- se reusan las tablas ya medidas en `docs/erp_productos_plan.md` y `docs/query_databases_plan.md`.

**Orden de los sistemas:** se decide (ver «Para decidir»). CONTPAQi es el más avanzado, porque ya tiene lector de catálogos.

**Cualquier otro sistema:** entra por importación Excel/CSV con el mismo formato normalizado, como ya hace `Receivables::Snapshot`.

**Cartera automática:** la sincronización llena `receivables` por `Receivables::Snapshot` con fuente `contpaqi`, `sae` o `microsip`. La cobranza deja de depender del Excel.

**Cómo se sincroniza:**
- Un job programado en la cola `scheduled_jobs` (Sidekiq aparte, `Plan-Capacidad.md`).
- Es incremental, por fecha de modificación o por folio.
- Cada consulta lleva tope de tiempo y de renglones, aplicados en la base.
- Para los sistemas que viven en la PC del cliente: un **programa local de sincronización** (servicio de Windows) que lee la base y **manda** los datos a la API de Kontrolya, sin abrir puertos en su red. Mientras no exista, conexión directa donde se pueda.

**Cuándo se ve la última sincronización:**
- en cada respuesta («datos al 10-dic 07:00»);
- en Integraciones.

### 3. Tableros de control guardados
| Tabla | Qué guarda |
|---|---|
| `bi_dashboards` | Nombre, área (ventas, cobranza, atención, operación, clientes, dinero, o libre), dueño (`user_id`), compartido con roles (`access_role_ids`) o con todos, filtro general (periodo, vendedor), orden. |
| `bi_indicators` | **La pieza central.** Campos:<br>• `bi_dashboard_id`, título, área;<br>• `spec` (jsonb: el pedido de métrica);<br>• `kind`: métrica o lista del «quién»;<br>• `companion_spec` (opcional): indicador en pareja;<br>• orden y `pinned` (fijado arriba);<br>• `verified` (bool);<br>• `state`: aprendiendo, activo o informativo.<br>**Control** (jsonb `control`, opcional):<br>• meta: fija, del presupuesto o sugerida por la historia;<br>• o regla sin meta: contra el periodo anterior, contra el año pasado o tendencia;<br>• umbrales de 🟢🟡🔴, acciones por color, autonomía (avisar, proponer o actuar);<br>• frecuencia de revisión, enfriamiento y a quién avisa.<br>Sin `control` es **informativo** (gris). **No guarda tipo de gráfica, tamaño ni posición:** la vista se genera. |
| `bi_metric_definitions` | Métricas que aprueba la empresa (caso B): fórmula sobre el modelo, quién la aprobó, «verificada». |
| `bi_requests` | Registro de demanda: la pregunta, el caso (B, C o D), qué faltó, usuario, estado (nueva, atendida, descartada). |
| `bi_snapshots` | Fotos diarias de las métricas «de foto» (embudo abierto, cartera, existencias), para poder comparar contra el pasado. |
| `bi_routines` (BI3) | Tablero o métrica, a quién, por dónde (WhatsApp o correo), cada cuándo, umbral para avisos. |

**Permisos del tablero:**
- El tablero se comparte por rol, pero **cada quien ve sus números**:
  - el vendedor solo lo suyo;
  - quien tiene «todo», todo;
  - sin `see_amounts`, sin montos.
- Las preguntas se guardan; los datos no.
- **Caché de resultados:** en Redis, por `spec` + usuario, unos minutos. Los datos del sistema administrativo ya son locales, así que no se satura su servidor.

### 4. Experiencia
**Constructor › Tableros** (solo el Administrador, como hoy el Constructor):
- **A la izquierda, la plática con Dali.** Dali pregunta **«¿qué quieres controlar?»**, no «¿qué gráfica quieres?». Por ejemplo: «quiero vigilar las ventas del mes contra la meta, y si van mal, que se les ofrezca algo a los que dejaron de comprar».
- **A la derecha, el indicador en vivo con datos reales.** Se ve tal como quedará en el dashboard generado, con su color y lo que haría hoy la regla. Debajo, los botones:
  - **Ajustar meta o regla**;
  - **Ver detalle**;
  - **¿Cómo se calculó?**;
  - **Guardar en tablero** (elige el tablero y quién lo ve).
- **Plantillas por giro**, para que no empiece en blanco: Ventas, Cobranza, Taller, Ruta, Despacho, Servicio. Son 6–8 indicadores cada una, con metas de arranque.

**El dashboard generado** (`Bi::Board::Layout`):
- Agrupa por área.
- La gráfica se escoge por tipo:
  - dinero o cantidad en el tiempo: número + línea de tendencia;
  - comparativo: barras;
  - lista del «quién»: tabla con acción por renglón;
  - pareja: línea doble.
- Los fijados van primero.
- **Detalle por indicador**, siempre igual:
  - tendencia de 12 periodos;
  - comparativos;
  - desglose por cada corte permitido;
  - lista del «quién»;
  - «cómo se calculó»;
  - bitácora.
- La misma vista se usa en la compu, en el celular, en el parte del día y en las tarjetas de Dali.
- **Bandeja de «Lo que pediste y no hay»**: los casos B, C y D, con su botón para resolverlos (aprobar la fórmula, conectar, crear el campo, importar).

**Informes › Tableros de control** (el apartado donde se guardan):
- lista de tableros visibles para el usuario;
- **arriba, un semáforo por área**: Ventas 🟡 · Cobranza 🔴 · Atención 🟢 · Operación 🟢 · Clientes 🟡 · Dinero 🟢;
- en cada indicador de control:
  - valor, meta, tendencia y color;
  - **«qué se está haciendo»**: el agente, la tarea o la campaña que ya trabaja en ese rojo;
- filtro general de periodo y vendedor;
- **bajar al detalle con acción**: desde «quién me debe» se crea una tarea, una campaña de cobranza o se abre el caso.

**En el celular:**
- La misma pantalla, acomodada en una columna: semáforos por área, luego indicadores, luego detalle.
- Se aprueba con un toque lo que proponen las reglas.
- También desde Dali (`/dali`): «¿qué está en rojo?», «enséñame el tablero de cobranza».

**En cascada por persona:**
- El mismo tablero, con las mismas reglas, se ve en **Mi día** de cada quien con **sus** números y **su** meta.
- El dueño ve la empresa; el vendedor ve lo suyo.

**Metas:**
- **Sin meta no hay semáforo.** Ventas ya tiene meta (presupuesto de ventas).
- Para lo demás, Kontrolya **sugiere la meta con la historia** («tu promedio de 12 semanas es 18 min»), y cada plantilla por giro trae metas de arranque. El dueño las ajusta.

**Pocos indicadores:**
- 6–8 de control de arranque por giro.
- El rojo siempre significa «aquí hay algo que hacer». Un tablero con 30 rojos se deja de mirar.

**Dali asistente** (barra de arriba y celular):
- **Herramientas nuevas:**
  - `bi_list_dashboards`;
  - `bi_show_dashboard`, que regresa el dashboard generado como tarjetas (semáforos e indicadores);
  - `bi_add_indicator`, que deja la pregunta lista para «agregar al tablero» (se guarda en el Constructor);
  - `bi_ask`, el dato suelto con el catálogo de métricas.
- **Permisos:** respeta los del usuario, como las demás herramientas (`assistant/capabilities.rb`).
- **Si el dato no está** (caso B, C o D): lo explica y lo registra en `bi_requests`.

**Rutinas (BI3):**
- «mándame este tablero cada lunes a las 8» por WhatsApp o correo;
- «avísame si la cartera vencida pasa de X».

## Vigilancia: el BI que actúa
**La idea:** el dueño no tiene que estar mirando tableros. Kontrolya revisa la operación sola, todo el día, con las mismas métricas del catálogo. Cuando algo cambia:
1. lo detecta;
2. averigua por qué;
3. propone o hace algo;
4. después mide si funcionó.

**Por qué es la ventaja:** en el mercado solo avisan:
- Power BI manda alertas por umbral;
- Tableau Pulse e Inspector mandan alertas a Slack;
- Databox tiene Routines.

Nadie conecta el aviso con un agente que **haga** algo dentro del mismo sistema. Nosotros ya tenemos los agentes, las campañas, las tareas y WhatsApp.

### Qué se puede vigilar
| Tipo | Ejemplo |
|---|---|
| **Umbral** | Cartera vencida mayor a $500,000. Conversaciones sin atender por más de 15 min. |
| **Contra la meta o el ritmo** | Al día 15 vamos a menos del 80% del ritmo para la meta del mes. |
| **Contra el pasado** | Ventas de la semana 20% abajo de la misma semana del mes o del año anterior. |
| **Tendencia** | Tres semanas seguidas bajando la tasa de cierre. |
| **Fuera de lo normal** | Se aleja de su comportamiento de las últimas 8–12 semanas (con `bi_snapshots`). |
| **Lista de registros: el «quién»** | Clientes que compraban cada mes y llevan 60 días sin comprar. Cotizaciones enviadas sin respuesta 3 días. Clientes que vencieron hoy. Productos por agotarse (BI2). |

Hay dos clases, porque actúan distinto:
- **Métrica del negocio**, por ejemplo «bajaron las ventas»: dispara un **diagnóstico** y una acción general.
- **Lista de registros**, por ejemplo «estos 23 clientes dejaron de comprar»: dispara una **acción por registro**, como una campaña, un seguimiento o una tarea por cliente.

### Qué pasa cuando se dispara
1. **Diagnóstico con Dali.** Antes de actuar, baja al detalle para explicar el porqué. Por ejemplo: «bajaron las ventas 18%; el 70% de la caída es de 2 vendedores y de la línea X; hay 14 clientes frecuentes sin pedido». Eso evita actuar a ciegas.
2. **Acción**, del **catálogo único de acciones**: el mismo de `Plan-Delegar-Agente-Caso.md`, que aquí se vuelve realidad. No se crea uno aparte.

| Acción | Con qué se hace (ya existe) |
|---|---|
| Avisar al dueño o al responsable por WhatsApp, notificación, correo o «Mi día» | Avisos push de Dali, tareas en Mi día, plantilla de WhatsApp |
| Crear una tarea o un caso con responsable y fecha | `case_tasks`, `case_tickets` |
| Delegar a un agente: Seguimiento IA, Cobranza, Atención a prospectos | `ai_follow_ups`, agente Cobranza, agentes listos |
| Lanzar una campaña: Reactivar, Ofrecer, Recordar, Encuesta | Campañas Motor 2.0 (`tracking_campaigns`) |
| Reasignar o escalar | Escalamiento por bandeja, `ActionService#assign_agent` y `assign_team` |
| Abrir un caso de recuperación | Ya existe en Encuestas |
| Pausar algo que está fallando, por ejemplo una campaña con muchas fallas | `tracking_campaigns` en pausa |
| Correr una automatización existente | `AutomationRule` |

### Tres niveles de autonomía (el dueño los elige por vigilancia)
| Nivel | Qué hace | Cuándo usarlo |
|---|---|---|
| **1. Avisar** | Solo avisa, con el diagnóstico. | Para empezar, o métricas delicadas. |
| **2. Proponer** (**por omisión**) | Dali deja la acción **lista**, por ejemplo «campaña Reactivar a estos 14 clientes, con este mensaje». El dueño la aprueba **con un toque desde WhatsApp o desde la app**. | La mayoría. |
| **3. Actuar solo** | La hace sin preguntar, **con topes**: máximo de contactos por día, horario, presupuesto de IA y solo acciones permitidas. Siempre deja bitácora y se puede deshacer o pausar. | Lo repetitivo y probado: seguimiento de cotizaciones o cobranza de recién vencidos. |

**Reglas para no hacer ruido ni daño:**
- **Enfriamiento:** no se repite la misma vigilancia en X días.
- **Mínimo de datos:** no compara contra muestras chicas.
- **Avisos agrupados** en un solo mensaje.
- **Respeta el horario** de la empresa.
- Mandar mensajes a muchos clientes **nunca** viene en «actuar solo» por omisión.

### El dueño tranquilo
- **«Lo que vigila tu Kontrolya»:** la lista de vigilancias con semáforo (verde, amarillo, rojo), con lo que detectó y lo que hizo.
- **Bitácora:** qué detectó, qué diagnóstico dio, qué acción se tomó, quién la aprobó y **qué resultado tuvo**. Por ejemplo: «de los 14 clientes, 5 volvieron a comprar, $83,000». Así se mide si la vigilancia sirve y se ajusta.
- **Parte del día** por WhatsApp a la hora que elija el dueño: semáforo del negocio, lo que hicieron los agentes, y lo que necesita de él (las propuestas por aprobar).
- **Dali asistente** responde «¿cómo va mi negocio?» y «¿qué hicieron los agentes ayer?», y deja aprobar propuestas en la plática.

### Plantillas de vigilancia por giro
Vienen listas en el Constructor y el dueño las prende y ajusta:

| Área | Vigilancia | Acción sugerida |
|---|---|---|
| Ventas | Ritmo del mes menor al 80% de la meta | Diagnóstico + aviso a vendedores + propuesta de campaña a clientes frecuentes sin pedido |
| Ventas | Cliente frecuente sin comprar en 2× su ciclo normal | Seguimiento IA o campaña Reactivar |
| Cotizaciones | Enviada sin respuesta en 3 días | Seguimiento IA de la cotización |
| Cotizaciones | Oportunidad grande estancada más de N días en la misma etapa | Tarea al vendedor + aviso al dueño |
| Cobranza | Factura vencida 1–15 días | Agente Cobranza (actuar solo, con topes) |
| Cobranza | Cartera vencida mayor a X, o promesa de pago incumplida | Aviso al dueño + tarea al cobrador |
| Atención | Sin atender más de N min, o primera respuesta que empeora | Escalamiento (ya existe) + aviso |
| Atención | La IA pasa a humano más de lo normal | Aviso al Administrador para revisar el agente |
| Servicio y taller | Fecha promesa vencida, o retrabajo alto | Aviso al cliente + tarea al jefe de taller |
| Clientes | NPS o calificación baja | Caso de recuperación (ya existe) |
| Inventario (BI2) | Producto por agotarse según lo que se vende | Tarea de compra al responsable |
| Ruta | Diferencia de efectivo en la liquidación, o muchos «sin venta» | Aviso al supervisor |
| Agentes IA | Fallas de WhatsApp o consumo de IA fuera de lo normal | Aviso al Administrador + pausa de la campaña |

### Por dentro
| Tabla | Qué guarda |
|---|---|
| *(sin tabla aparte)* | **Las reglas viven en el indicador** (`bi_indicators.control`): la regla del semáforo **es** la vigilancia. No hay `bi_monitors` por separado. Las vigilancias de «lista de registros» (clientes que dejaron de comprar) son indicadores de tipo lista con su control. |
| `bi_indicator_checks` | Cada revisión: valor, color, si se disparó, diagnóstico |
| `bi_interventions` | Lo que se hizo: acción, estado (propuesta, aprobada, hecha, rechazada, deshecha), quién aprobó, registros afectados, **resultado medido** después |

- **El motor:**
  - `Bi::Controls::RunJob` en la cola `scheduled_jobs`: revisa cada indicador con control, cada hora o cada día según su frecuencia;
  - se evalúa con `Bi::Query`, que ya aplica los permisos del dueño de la vigilancia.
- **Catálogo de acciones** (`app/services/actions/catalog.rb`):
  - cada acción declara sus parámetros, si necesita aprobación y sus topes;
  - por dentro llama a los servicios que ya existen;
  - lo usan **las vigilancias, las automatizaciones y el «Delegar a agente» del caso**.
- **Avisos al dueño por WhatsApp:** fuera de la ventana de 24 h se manda con **plantilla aprobada** («Kontrolya detectó algo, toca para ver»). Si no hay plantilla, se manda notificación push o correo.
- **Resultado medido:** cada acción define cómo se mide y en cuánto tiempo. Por ejemplo: «ventas de esos clientes en 30 días», o «cobrado de esas facturas en 15 días».
- **Va en los dos Dali:**
  - el Constructor arma las vigilancias platicando («avísame si bajan las ventas y ofréceles algo a los que dejaron de comprar»);
  - el asistente informa y deja aprobar.

## Un BI que vive en Kontrolya (lo que un BI aislado no puede)
**(2026-12-10)** Un BI aislado (Power BI, Metabase) solo ve las tablas que le conectan y no puede hacer nada con lo que ve. El de Kontrolya vive dentro del ecosistema. Ve **por qué** pasan las cosas, porque tiene las conversaciones, los agentes y las campañas. **Actúa**, porque tiene agentes, WhatsApp, tareas y campañas. Y **captura el dato que falta**, porque tiene Dali, el portal del cliente, las encuestas y el Constructor.

| # | Qué aprovecha del ecosistema | Lo que da al dueño | Etapa |
|---|---|---|---|
| 1 | **La voz del cliente:** conversaciones, `messages.sentiment`, `contact_trackings.last_intent`, objeciones de los agentes listos, temas de encuestas, «Análisis de conversaciones» | **«Por qué no me compran»**: motivos de pérdida + objeciones del chat + temas de las encuestas, por producto, vendedor y campaña. **Demanda no atendida**: lo que preguntan y no tenemos, o no tenemos en existencia | BI1 |
| 2 | **Recorrido completo:** campaña → conversación → oportunidad → cotización → venta → cobro (`contact_trackings.quote_id`/`contract_id`, `conversations.campaign_id`, `quote_milestones`, `receivable_events`) | **ROI real** de cada campaña, evento, bandeja y origen: lo que se **cobró**, no solo «leads» | BI1 (Kontrolya) / BI2 (cobro del sistema administrativo) |
| 3 | **Agentes de IA:** `ready_agent_sessions`, citas, cotizaciones del chat, traspasos, consumo de IA (`ai_usage_daily`) | **«Tu agente vendió $X y costó $Y»**: rendimiento de cada agente contra su costo. Conversaciones donde falló, que van al probador para entrenarlo | BI1 |
| 4 | **Salud del cliente:** compras y su ciclo, cartera, NPS/CSAT, casos abiertos, conversaciones, contrato por vencer, horas consumidas | **Puntaje de salud** por cliente y **riesgo de perderlo**. Alimenta la Vigilancia: «estos 6 clientes grandes están en riesgo» → Seguimiento IA o tarea al responsable | BI3 |
| 5 | **Dinero que viene:** promesas de pago, vencimientos de la cartera, hitos de cobro, `contracts.next_charge_on`, renovaciones, embudo ponderado y fecha de cierre esperada. Con BI2, también cuentas por pagar | **Flujo de efectivo proyectado** a 30/60/90 días (lo nº 1 que piden los dueños), con lo que entra según Kontrolya y lo que sale según el sistema administrativo | BI2 |
| 6 | **El equipo:** tiempo dedicado, tareas a tiempo, primera respuesta, ventas, visitas de ruta, reportes de cierre, `hourly_cost` | **Tarjeta por persona** (lo que vende, lo que atiende, lo que cuesta) y rentabilidad por cliente con el costo real de su atención | BI1 |
| 7 | **BI dentro de cada pantalla**, no solo en Informes | Indicadores en contexto. En la ficha del cliente: «compra cada 32 días y lleva 45», «te debe $X», «NPS 6». En el caso: «se tarda 2× lo normal en esta etapa». En **Mi día** de cada vendedor: su meta, su ritmo y sus clientes por recuperar | BI1 |
| 8 | **Capturar el dato que falta (caso D) con el ecosistema** | Dali le pregunta por WhatsApp al vendedor el motivo de pérdida. El agente le pide al cliente el dato que falta. Una encuesta mide lo que no se medía. El portal le pide documentos. El Constructor crea el campo o la etapa | BI1 / BI4 |
| 9 | **Portal del cliente y Distribuidores** | **Tableros hacia afuera.** Al cliente: horas consumidas de su póliza, historial de servicio de su equipo, cumplimiento de sus obligaciones (despacho contable). Al distribuidor: sus ventas contra su meta. Al dueño: rendimiento por distribuidor | BI3 |
| 10 | **Mi capacitación y el probador** | Si un vendedor pierde por la objeción «precio» más que los demás, le sugiere la lección. Si un agente falla en un tema, propone entrenarlo con esas conversaciones | BI3 |
| 11 | **Muchas empresas del mismo giro en Kontrolya** | **Comparativo anónimo contra su giro**, solo con permiso de la empresa: «tu tiempo de respuesta es 3× el de las estéticas en Kontrolya», «tu tasa de cierre está en el 25% de arriba». Ningún BI aislado lo tiene | BI5 |
| 12 | **Dali como narrador** («Explícame la semana» ya existe en Mi negocio) | El parte del día y de la semana explica qué pasó, por qué y qué se hizo, en dos párrafos y no en 20 gráficas | BI3 |
| 13 | **Agenda, eventos, taller y ruta** (módulos) | Ocupación y faltas que disparan la lista de espera. ROI de un evento (asistió → compró). Equipos que regresan al taller (retrabajo). Rutas que no se pagan solas (venta contra viáticos) | BI1 (con su módulo prendido) |

**Reglas para estas piezas:**
- Todo sale del mismo catálogo de métricas (`Bi::Query`) y con los mismos permisos.
- La pieza #11 usa solo cifras agregadas de **10 cuentas o más** del giro. Nunca datos de otra empresa. La cuenta decide si participa y lo puede apagar.
- Las piezas hacia afuera (#9) solo muestran lo que la empresa elige compartir, y por la liga de su portal.

## Huecos de Kontrolya que hay que cerrar
| Falta | Qué se hace | Etapa |
|---|---|---|
| Costo en cada partida | `quote_items.unit_cost`, tomado de `catalog_items.cost` al cotizar. Sin eso no hay utilidad por venta, cliente ni producto. | BI0 |
| Fotos históricas | `bi_snapshots` diario: embudo abierto, cartera, existencias. Hoy solo hay la foto de hoy. | BI0 |
| Consumo de IA consultable | Tabla `ai_usage_daily` (cuenta, agente o Dali, día, usos, tokens, costo estimado). Hoy está disperso en jsonb y en Redis. | BI0 |
| Pagos recibidos con historial | Pagos de contratos con monto y fecha (hoy solo `last_paid_on`); se juntan con `receivable_events`, `delivery_stops.collected` y `quote_milestones`. | BI2 |
| Gastos generales y proveedores | Versión sencilla: gastos por categoría y proveedor. O del sistema administrativo (`admin_purchases`, `admin_payables`). | BI2 |
| Presupuesto por producto o línea | Las columnas ya existen en `sales_budget_lines`; falta usarlas en el informe y en las métricas. | BI1 |
| Costo de campañas | Costo por campaña, para costo de adquisición y retorno. | BI3 |
| Supervisor por equipo | Hoy el Supervisor ve toda la cuenta. Nivel «equipo» en `Access::Grant` por `team_id`. | Decidir |

## Seguridad que se arregla antes (BI0)
- Cifrar `external_db_connections.password`. Hoy está en texto plano.
- Respetar `read_only`, que hoy nadie lee, y recomendar un usuario de solo lectura del lado del sistema administrativo.
- La consola (`external_db_console_controller.rb`, `run`):
  - que corra solo las consultas permitidas al rol;
  - que pida la capacidad `erp_connection`.
- Firebird con tiempo límite.
- Tope de renglones en la base (`FIRST`/`TOP`), no en Ruby.

## Etapas
| Etapa | Qué incluye | Valor |
|---|---|---|
| **BI0 Cimientos** | Catálogo de métricas sobre lo que ya calculamos (`Bi::Query` y los conjuntos); `bi_snapshots`; costo en partidas; `ai_usage_daily`; seguridad del sistema administrativo | Números confiables, iguales en todos lados, con historia |
| **BI1a Piloto** | Plantilla Ventas y Cobranza con métricas que ya existen; dashboard generado con detalle por indicador; avisos y propuestas; vista de celular. Se da a 3–5 dueños y se miden aperturas, rojos con acción, propuestas aprobadas y preguntas a Dali fuera del tablero | Comprobar con dueños reales que el camino sirve antes de construir todo |
| **BI1 Tablero de control** | Constructor › Tableros («¿qué quieres controlar?»); Informes › Tableros de control con el **dashboard generado** a partir de los indicadores (meta, semáforo y reglas con «avisar» y «proponer»; informativos en gris); detalle automático por indicador; vista de celular; Dali (ver, preguntar, aprobar, «agregar al tablero»); metas sugeridas y reglas sin meta; plantillas por giro con estado «aprendiendo»; indicadores en pareja; exportar a Excel; los cuatro caminos y `bi_requests`; presupuesto por línea | El dueño ve su empresa en semáforos, desde la compu o el celular, y sabe dónde actuar |
| **BI2 Sistema administrativo** | Modelo administrativo, sincronización del primer sistema (luego los demás), Excel/CSV universal, cartera automática, programa local | Utilidad, flujo, inventario, compras y cuentas por pagar |
| **BI3 Reglas que actúan** | Catálogo único de acciones (agentes, campañas, tareas, automatizaciones); diagnóstico de Dali antes de actuar; bitácora con resultado; «qué se está haciendo» en cada rojo; parte del día por WhatsApp; cascada a Mi día; `bi_routines`; costo de campañas | El dueño está tranquilo: cada rojo ya tiene a alguien (o a un agente) trabajando en él |
| **BI4 Métricas nuevas con aprobación** | Caso B completo (fórmulas que propone Dali y aprueba el Administrador). Caso C con consultas que propone Dali sobre el modelo administrativo, aprobadas antes de correr | El modelo crece sin programar |
| **BI5 Actuar solo** | Nivel 3 con topes, deshacer, «fuera de lo normal» con la historia, y resultado medido de cada acción en la bitácora. Comparativo anónimo contra el giro | Los agentes trabajan solos en lo probado y se ve cuánto dinero recuperan |

Las piezas de «Un BI que vive en Kontrolya» se reparten en estas etapas según la columna «Etapa» de su tabla.

Cada etapa:
- prende detrás de la capacidad del módulo;
- actualiza la guía de Dali (`config/assistant/guides`) y su pieza en el Constructor (`config/builder_pieces.yml`);
- se registra en `Capacidades-y-Giros.md`.

## Módulo
- **«Tablero de control»** (`control_board`) en `config/kontrolya/modules.yml`, con 30 días de prueba como los demás.
- **De base, sin módulo:** las preguntas sueltas a Dali con las métricas de lo que la cuenta ya usa. Así cualquiera prueba el valor.
- **Con el módulo:** tableros de control guardados (indicadores con semáforos y reglas, y su dashboard generado), vista de celular, rutinas, sistema administrativo y métricas nuevas.

## Para decidir
1. **¿Qué sistema administrativo va primero?** Depende de quién lo pidió. CONTPAQi es el más avanzado.
2. **¿Programa local de sincronización** (recomendado) **o solo conexión directa** donde se pueda?
3. **¿Agregamos el nivel «Supervisor ve su equipo»?** Para tableros compartidos se va a pedir.
4. **¿Qué va de base y qué va en el módulo?** La propuesta está arriba.
5. **Gastos generales:** ¿los capturamos en Kontrolya o solo los traemos del sistema administrativo?
6. ~~Nombre~~ **Decidido (2026-12-10): «Tablero de control».** Primero el control; el dashboard se genera de los indicadores.
7. **Aviso al dueño por WhatsApp:** ¿desde qué número sale la plantilla, el de Kontrolya o el de la empresa del cliente?

## Riesgos
- **Números distintos entre pantallas:** se evita porque el catálogo llama a los mismos servicios que los informes.
- **Sistemas administrativos con variantes por versión** (SAE 7/8/9, CONTPAQi por ejercicio):
  - el mapeo se prueba con bases reales de clientes;
  - las variantes se guardan en `options` de la conexión.
- **Costo del cálculo en cuentas grandes:**
  - caché en Redis;
  - fotos diarias;
  - índices nuevos según `Plan-Capacidad.md`.
- **Gasto de IA:** bajo, porque Dali solo traduce la pregunta. Igual cuenta dentro del tope de «Dali incluido» (`Kontrolya::AiTrial`).

## Fuentes
- Looker y su capa semántica: https://cloud.google.com/blog/products/business-intelligence/how-lookers-semantic-layer-enhances-gen-ai-trustworthiness
- Power BI Copilot, preparar el modelo: https://learn.microsoft.com/power-bi/create-reports/copilot-prepare-data-ai
- ThoughtSpot coaching: https://docs.thoughtspot.com/cloud/latest/spotter-coach-after
- Metabase Metabot: https://www.metabase.com/docs/latest/ai/metabot
- Spider 2.0: https://arxiv.org/abs/2411.07763
- data.world (Sequeda): https://arxiv.org/abs/2311.07509
- dbt, capa semántica contra texto→SQL 2026: https://docs.getdbt.com/blog/semantic-layer-vs-text-to-sql-2026
- Estudio de capa semántica 2026: https://arxiv.org/abs/2604.25149
- CONTPAQi Analiza: https://cdn.uc.assets.prezly.com/ee8eb802-ea82-4731-9808-f4fa24655831/-/inline/no/CONTPAQi_ABR2025_Lanzamiento_Analiza_VF%20(2).pdf
- Documentos internos: `docs/query_databases_plan.md`, `docs/query_databases_pendientes.md`, `docs/erp_productos_plan.md`.
