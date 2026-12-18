# Capacidades de Kontrolya y giros

> Registro vivo (desde 2026-11-29). De aquí en adelante se construye por **capacidades**: cada pieza nueva se
> agrega a este documento con su nivel, los giros que la usan y los candidatos. Un giro nuevo se arma con
> las capacidades que ya existen y solo se programa lo que falte.

## Reglas

1. **El código nunca pregunta «¿qué giro eres?» ni «¿qué sector?»; pregunta «¿tienes prendida esta
   capacidad?»** (`account.capability?(:clave)`, ver «En el código» abajo).
2. **Cuatro capas** (Plan-Organizador-Sectores): Tu empresa > Giro > Sector > General. Las capacidades nacen en
   el código y se clasifican **una sola vez**: **general** (para todos) o **del sector** (base u opcional en cada
   sector). **Generales** (2026-11-30): todo lo de cotización, agenda, chat, cobranza, clientes/contactos, agentes,
   informes y campañas, y el catálogo de productos; van prendidas en cualquier sector y no se apagan. **Del
   sector**: lo de servicio y lo que dentro de cada área solo sirve a ciertos giros. **El sector recomienda, no amarra**:
   lo de otro sector se prendía desde Ajustes › Tu empresa › Capacidades (2026-12-03: ver regla 7, solo módulos). **El giro solo personaliza**
   (vocabulario, receta, qué viene prendido); no agrega capacidades.
3. **Niveles de una capacidad**
   - **Núcleo**: la usan todos; no se apaga.
   - **Compartida**: nació para un giro y sirve a varios (o se diseñó así).
   - **Exclusiva**: solo tiene sentido en un giro (se hace aparte, colgada del núcleo).
4. **Apagada es apagada en todos lados** (2026-11-30): una capacidad del sector se respeta en el menú, la pantalla
   (`helper/routeCapabilities.js` → «Esta parte está apagada»), el servidor (`requires_capability :clave` o
   `capability?(:clave)`), Dali y los agentes, y sus procesos automáticos. Lo que comparten otras pantallas (p. ej. la
   lista de tipos de equipo) se deja. `spec/services/kontrolya/capabilities_enforcement_spec.rb` falla si una
   capacidad nueva no lo cumple.
5. **Al crear una capacidad** se llena su ficha: qué hace · nivel · usan · candidatos · depende de · cómo se
   prende. Al diseñarla se revisa contra los candidatos («¿y si fuera un auto?, ¿un contador?») antes de
   programar.
6. **Al llegar un giro nuevo** se revisa la columna de candidatos: lo que ya está hecho entra a su receta sin
   programar.
7. **El cliente solo ve módulos** (2026-12-03). Las capacidades quedan como el **mapa interno**: qué opciones del menú,
   pantallas y procesos dependen de cada módulo (`config/kontrolya/modules.yml`). En Ajustes › Tu empresa solo hay
   «Módulos» (ya no «Capacidades»): prender uno prende todo lo que trae y apagarlo lo oculta todo. Una parte suelta
   solo la apaga Kontrolya desde el súper administrador («Partes de los módulos»); las cuentas de antes conservan
   las partes que habían apagado. Toda capacidad que se apaga debe ser de un módulo; si no, es **general**.
   C-PROY (Proyectos) pasó a general (bandera `case_project` prendida para todos, migración 20261209110000) y
   C-TALLER-INT va con el módulo Taller. Se quitó el módulo «Servicio en campo»: C-CAMPO, C-MANT y C-PORT son
   generales (las visitas de los técnicos y los mantenimientos van en Servicio; el portal lo usan visitas, taller y
   «Calificar al cerrar»). Quedan 4 módulos: Taller, Venta en ruta y reparto, Despacho contable, Servicios
   profesionales. Luego también se quitó «Servicios profesionales»: C-BOLSA y C-HORAS-COBR son generales; las horas
   cobrables solo aparecen donde hay qué cobrar (`BillableHours.applies_to?` / `in_use?`: tarifa del cliente, producto
   de tarifa o póliza con horas), y «Horas por cobrar» sale en el menú con la capacidad virtual `hourly_billing`.
   Quedan 3 módulos: Taller, Venta en ruta y reparto, Despacho contable.
   La clase Orden de trabajo (bandera `case_work_order`) también es de base, como Proyectos (misma migración
   20261209110000).
8. **Nada nuevo en `config/features.yml`** (2026-12-03): las banderas del súper administrador quedan como estaban y
   todas las que son función vienen prendidas de base (migración 20261209130000; apagadas solo las que esconden cosas
   a los agentes, las de pago de Chatwoot y `erp_connection`). Una función nueva de Kontrolya se controla solo como
   capacidad (`config/kontrolya/capabilities.yml`): al definirla se decide si es de base o va en un módulo.

## Método para un giro nuevo

1. **Ubicarlo en su sector** (trae las capacidades del sector).
2. **Lo que ya tenemos**: capacidades hechas que entran tal cual.
3. **Lo que falta**: cada pieza con su ficha (nivel y a qué otros sectores sirve).
4. **Diseñar lo que falta contra los sectores candidatos**, antes de programar.
5. **Ordenar**: primero lo que abre más giros. Al terminar, actualizar este registro.

Estado: **✅ hecho** (en develop o en rama) · **🟡 parcial** (existe una parte) · **⬜ por hacer**.

---

## 1. Capacidades de núcleo (todos los giros)

| Clave | Capacidad | Estado |
|---|---|---|
| N-CONV | Bandeja de conversaciones (WhatsApp, correo, chat de la página) | ✅ |
| N-CONT | Contactos y organizaciones (etapa prospecto/cliente, responsable fijo, unir contactos) | ✅ |
| N-EMB | Embudo de contactos | ✅ |
| N-CASOS | Casos con tipos, etapas, SLA, actividad, reportar avance, plantilla de tareas por etapa | ✅ |
| N-OPOR | Oportunidades (casos comerciales) y presupuesto de ventas | ✅ |
| N-TAREAS | Tareas, Mi día, agenda con Google, tareas que se repiten, cancelar/convertir | ✅ |
| N-ROLES | Roles y permisos (5 roles) | ✅ |
| N-DALI | Asistente Dali con guías de uso | ✅ |
| N-AGENTES | Agentes listos: Atención a prospectos, Atención a clientes (áreas), Seguimiento IA | ✅ |
| N-CAMP | Campañas (invitar, ofrecer, reactivar, encuesta, recordar) y Vendedor de campaña | ✅ |
| N-PLANT | Plantillas de WhatsApp (con IA) y respuestas predefinidas | ✅ |
| N-CONOC | Base de conocimiento y Centro de ayuda | ✅ |
| N-ACAD | Academia (Mi capacitación) | ✅ |
| N-REP | Reportes y dashboards | ✅ |
| N-REGLAS | Reglas de uso del equipo: el admin elige qué se audita (siguiente paso, agente de seguimiento, cierre al día, tareas vencidas, agendadas sin reportar…) y su tolerancia en Ajustes › Reglas de uso; cada quien ve cómo va en Mi resumen y supervisor/admin ven a todo el equipo | ✅ (2026-12-02; faltan estancadas, cotización con seguimiento y pospuestas de más) |
| N-VOCAB | Vocabulario por giro (palabras clave con singular, plural y género) | ⬜ |
| N-GIRO | Recetas de giro: elegir giro, vista previa, aplicar sin pisar | ⬜ (en pausa, se sigue pensando) |

## 2. Capacidades compartidas y exclusivas

| Clave | Capacidad | Nivel | Estado | Usan | Candidatos |
|---|---|---|---|---|---|
| C-CAT | Catálogo de productos y servicios (impuestos, retenciones, unidades, moneda, duración) | Compartida | ✅ | Todos los que venden | — |
| C-COT | Cotizaciones con formatos y PDF, liga pública, autorizar por partes | Compartida | ✅ | Estética, taller, TI, comercializadoras | Todos |
| C-COT-CHAT | Cotizar en el chat («su cuenta») con el agente | Compartida | ✅ | Estética | Comercializadoras, TI |
| C-CITA | Citas de servicio con duración del catálogo | Compartida | ✅ | Estética | Consultorios, veterinarias, ópticas, talleres |
| C-CAMPO | Servicio en campo (antes «Trabajo en campo»): órdenes de trabajo con visita, Agendar visitas, Mis trabajos, reporte con firma, checklist. Desde 2026-12-01 «Mis visitas» y las visitas de agenda (vendedores) van sin esta capacidad | Compartida | ✅ | Servicio en campo, TI | Comercializadoras (vendedores en ruta), unidades (recorridos) |
| C-MANT | Mantenimientos programados por fecha | Compartida | ✅ | Servicio en campo, taller | TI, renta de equipo |
| C-CONTR | Contratos / servicios recurrentes (fin, renovación automática, producto, equipo) | Compartida | ✅ | Servicio en campo | TI (pólizas), contadores (iguala), seguros (pólizas) |
| C-COBR | Cobranza (cartera por Excel/CSV + agente) | Compartida | ✅ | — | Contadores, TI, comercializadoras, seguros, unidades (mensualidades) |
| C-TCLI | Tareas con el cliente y su portal (archivos, avisos, recordatorios) | Compartida | ✅ | — | Contadores (documentos), unidades (expediente), seguros (expediente) |
| C-PORT | Portales: de servicio (/servicio) y del cliente (/cliente) | Compartida | ✅ | Taller, campo | Todos los de servicio |
| C-TIEMPO | Tiempo dedicado y Reportar actividad | Compartida | ✅ | — | TI, contadores (rentabilidad, horas cobrables) |
| C-PROY | Proyectos (clase proyecto: fases y tareas) | Compartida | ✅ | — | TI (consultoría), remodelación |
| C-EVENT | Eventos (confirmó/asistió, captar en expo por NFC) | Compartida | ✅ | — | Unidades (open house), escuelas |
| C-DEMO | Kits de demostración (exportar/importar) | Núcleo interno | ✅ | Estética | Todos |
| C-EQUIPOS | Equipos del cliente con tipos y campos propios (Servicio › Equipos) | Compartida | ✅ | Taller | TI (equipos y licencias), veterinarias (mascota), seguros (bien asegurado) |
| C-MEDIDOR | Medidor de uso (km/horas, lecturas) y mantenimiento por uso | Compartida | ✅ | Taller | Autos, maquinaria, renta de equipo |
| C-RECEP | Recepción con hoja, fotos y firma | Compartida | ✅ | Taller | Autos (revisión al tomar la unidad), celulares, TI |
| C-REFAC | Refacciones pedidas al proveedor (llegó → avanza la orden) | Compartida | ✅ | Taller | TI y comercializadoras (pedido al mayorista: ver C-COMPRAS) |
| C-GARANT | Garantía por trabajo (fecha y uso) y retrabajos | Compartida | ✅ | Taller | Remodelación, instalaciones, TI |
| C-PROMESA | Fecha promesa con alerta de vencida | Compartida | ✅ | Taller | Remodelación, imprentas, TI (proyectos) |
| C-AG-TALLER | Agente: área «Taller» en Atención a clientes (cómo va, entrada, km, garantía) | Exclusiva por ahora | ✅ (rama 29nov) | Taller | Celulares, electrodomésticos, TI (reparaciones) |
| C-BOLSA | Bolsa de horas o incidentes en la póliza (descuenta, saldo, aviso al 80 %) (se hace en el plan de Contratos, fase «Lo incluido») | Compartida | ✅ (rama 29nov, Plan-Organizador-Sectores) | S1, S2 | TI, contadores, legales, agencias |
| C-VENCE | Renovaciones: avisos antes del fin, oportunidad de renovación y tareas al responsable (se hace en el plan de Contratos, fase «Automático»: vive en Contratos, el del contacto; no lo sustituye). Lo que no es contrato (e.firma, vacunas) se ve aparte cuando llegue su giro | Compartida | ✅ (rama 29nov, Plan-Organizador-Sectores) | S1, S2 | TI, seguros, contadores, gimnasios, veterinarias |
| C-HORAS-COBR | Horas cobrables con tarifa y reporte para facturar | Compartida | ✅ (rama 29nov, Plan-Organizador-Sectores) | S1, S2 | TI, contadores, legales |
| C-HITOS | Cobro por hitos: anticipo, avance, entrega | Compartida | ✅ (rama 29nov, Plan-Organizador-Sectores) | S1 | TI (proyectos), remodelación, eventos, unidades |
| C-COMPRAS | Pedido al proveedor ligado a la venta (fecha estimada, aviso al cliente) | Compartida | ✅ (rama 29nov, Plan-Organizador-Sectores) | S1, S3 | TI, comercializadoras |
| C-OBLIG | Calendario de obligaciones por régimen + tablero cliente × obligación | Compartida | ✅ (rama 29nov, Plan-Organizador-Sectores) | S2 | Contadores, legales, gestorías |
| C-DOCS-MES | Documentos que el cliente debe mandar (por mes o por trámite) con recordatorios. En Capacidades: «Pedir documentos al cliente» (2026-12-01) | Compartida | ✅ (rama 29nov, Plan-Organizador-Sectores) | S2 | Contadores, unidades (expediente del comprador), seguros, financieras |
| C-PAGO-CLI | Pago del cliente con fecha límite y comprobante («ya pagué»). Desde 2026-12-01 va siempre con C-OBLIG (`part_of: obligations`): una sola capacidad «Obligaciones, pagos del cliente y vencimientos», pestaña en Clientes › Obligaciones | Compartida | ✅ (rama 29nov, Plan-Organizador-Sectores) | S2 | Contadores (línea de captura), seguros (recibos), unidades (apartado) |
| C-VENCE-CLI | Vencimientos del cliente: e.firma, CSD y otros (poder, licencia) con su fecha; el .cer da fecha, RFC y número; avisos 60/30/7/0 al responsable y 30/7/0 al cliente; nunca el .key. Va con C-OBLIG (`part_of: obligations`), pestaña en Obligaciones y en la ficha (2026-12-01) | Compartida | ✅ (rama 1dic) | S2 | Contadores (e.firma, CSD), legales y gestorías (poderes, licencias) |
| C-RENTAB | Rentabilidad por cliente (iguala contra horas) | Compartida | ✅ (rama 29nov, Plan-Organizador-Sectores) | S2 | Contadores, TI |
| C-UNIDADES | Unidades en venta: tipos con campos, estado, fotos, ubicación, dueño. Clave `unit_inventory`, módulo «Venta de unidades» (`unit_sales`) | Compartida | ✅ (rama 6dic, Plan-Venta-Unidades U1) | S4 | Inmobiliaria, desarrolladora, lotes, autos, maquinaria |
| C-ENCUESTAS | Encuestas: catálogo (NPS, satisfacción, esfuerzo, abiertas, «¿quién te atendió?»), disparadores (casos, taller, visitas, eventos, contratos, conversaciones), liga y QR, entrevista, un solo registro de respuestas, caso de recuperación, reseña y referido, resultados por persona y por tema. Clave `surveys`, módulo «Encuestas» (`surveys`) | Compartida | ✅ (rama 7dic, Plan-Encuestas) | Todos | Cualquier giro |
| C-AGENDA-PRO | Agenda avanzada: horario por persona y excepciones, quién hace qué servicio, reglas, recursos, página pública de reservas, confirmación, faltas, lista de espera, anticipo y reportes. Clave `booking_pro`, módulo «Agenda avanzada». La base (tipos de cita y su motor) es para todos | Compartida | ✅ (rama 7dic, Plan-Agenda-Citas) | S1, S2, S3, S5, S6, S7 | Estéticas, barberías, consultorios, talleres, despachos, escuelas |
| C-TABLERO | Tablero de control: catálogo de métricas (config/kontrolya/bi_metrics.yml, Bi::Query, sin SQL libre), indicadores con meta o regla y semáforo, dashboard generado por área, detalle por indicador, avisos y propuestas de tarea, plantillas por área, exportar a Excel, fotos diarias y consumo de IA, Dali (bi_ask de base; tableros con el módulo) y «Lo que pediste y no hay». Clave `control_board`, módulo «Tablero de control» (`control_board`) | Compartida | ✅ (rama 10dic, 2026-12-11, Plan-Informes-BI BI0 + BI1a + BI1) | Todos | Cualquier giro |
| C-AGENTES-IA | Agentes de IA: Agentes listos, agentes a medida, Seguimiento IA y «Cómo habla tu empresa». Por ahora cierra sus pantallas (aviso «El módulo … no está activo») y la API de Agentes listos. 2026-12-16: «Delegar seguimiento» (conversación, caso, contacto, combo «Agente IA» y Dali) con candado y rechazado en el servidor; los seguimientos que corren quedan en espera sin el módulo. Campañas: sin el módulo solo por correo (WhatsApp con 🔒, aviso al elegirlo y la revisión no deja lanzar); por correo sin límite. Que los agentes listos dejen de contestar va con el licenciamiento. Clave `ai_agents`, módulo «Agentes de IA» (`ai_agents`, legacy_on: las cuentas de antes lo conservan) | Compartida | ✅ (rama 15dic_2, 2026-12-15) | Todos | Cualquier giro |
| C-FICHA-PUB | Ficha pública de una unidad para compartir | Compartida | ⬜ | — | Unidades |
| C-APARTADO | Apartado con depósito y vigencia (la unidad deja de ofrecerse) | Compartida | ⬜ | — | Unidades, eventos |
| C-VISITA-UNI | Visita a la unidad con resultado | Compartida | ⬜ (usa C-CAMPO) | — | Unidades (recorrido, prueba de manejo, demostración) |
| C-CORRIDA | Corrida de crédito (enganche, plazo, tasa → mensualidad) | Compartida | ⬜ | — | Unidades, seguros (prima a meses) |
| C-PERFIL | Perfil de búsqueda del prospecto + aviso de nuevas que le quedan | Compartida | ⬜ | — | Unidades, seguros |
| C-COMISION | Comisiones (interno, externo, compartida) | Compartida | ⬜ | — | Unidades, seguros, comercializadoras |
| C-PLAN-PAGOS | Plan de pagos propio → contrato + cobranza | Compartida | ⬜ (usa C-CONTR, C-COBR) | — | Lotes, desarrollos, previsión |
| C-PROYECTO-UNI | Proyecto → etapa/torre/manzana → unidad; plano de disponibilidad | Exclusiva | ⬜ | — | Desarrolladora, lotes |
| C-COT-COMP | Cotización comparativa (varias opciones: aseguradoras, versiones) | Compartida | ⬜ | — | Seguros, TI (opciones de equipo) |
| C-LISTA-PRECIOS | Lista de precios por cliente | Compartida | ⬜ | — | Comercializadoras, TI |
| C-PEDIDO-REC | Pedido recurrente («lo mismo de la vez pasada») | Compartida | ⬜ | — | Comercializadoras |
| C-TIPO-CAMBIO | Tipo de cambio al cotizar (precios en USD) | Compartida | 🟡 (el catálogo guarda moneda) | — | Comercializadoras, maquinaria |
| C-RECORDAR-VUELTA | «Te toca»: invitar a la siguiente cita según el servicio (corte cada 4 semanas, limpieza dental cada 6 meses) | Compartida | ⬜ | — | Estética, consultorios, veterinarias, ópticas, taller |
| C-PAQUETES | Paquetes prepagados de sesiones que se descuentan con cada cita (saldo visible) | Compartida | ⬜ | — | Spa, fisioterapia, depilación, gimnasios; parecido a C-BOLSA |
| C-EXPEDIENTE | Expediente del paciente con historial de consultas (cuidar la norma de expediente clínico) | Exclusiva | ⬜ | — | Consultorios, psicología, nutrición |
| C-ENCUESTA-CASO | Calificar el servicio al cerrar | Compartida | ✅ (rama 29nov, Plan-Organizador-Sectores) | S1, S2, S6 | TI, servicios con cita |


---

## 3. Sectores y giros

Numeración y estado de Plan-Organizador-Sectores (2026-11-29). En el código: `config/kontrolya/sectors.yml`.

**Generales, en todos los sectores (2026-11-30):** C-CAT, C-COT, C-COT-CHAT, C-COMPRAS, C-HITOS, C-COBR,
C-PAGO-CLI, C-CITA, C-TIEMPO, C-TCLI, C-CONTR, C-VENCE, C-RENTAB, C-ENCUESTA-CASO, C-EVENT. Por eso la última
columna solo lista las **del sector**.

| Sector | Clave | Estado | Giros | Capacidades del sector (además del núcleo) |
|---|---|---|---|---|
| **S0 · General** | `general` | Activo | Genérico (las cuentas de antes) | Todo lo que existe, prendido |
| **S1 · Servicio técnico** | `technical_service` | Activo (Fase 1) | Reparación en taller (autos, motos, celulares, cómputo, electrodomésticos, maquinaria); servicio en campo (clima, fumigación, solar, CCTV); **empresa de TI** | Base: C-EQUIPOS, C-PORT. Opcional: C-CAMPO, C-MANT, C-BOLSA, C-HORAS-COBR, taller (C-RECEP, C-MEDIDOR, C-GARANT, C-PROMESA, C-REFAC, C-AG-TALLER). Se puede prender: C-PROY, C-TALLER-INT |
| **S2 · Servicios profesionales** | `professional_services` | Activo (Fase 2) | Contadores, despachos legales, gestorías, consultoría | Base: C-OBLIG, C-DOCS-MES. Opcional: C-BOLSA, C-HORAS-COBR. Se puede prender: C-PROY |
| **S3 · Comercialización** | `trading` | Se da por hecho | Distribuidores y mayoristas B2B, fabricantes que venden a empresas | Opcional: C-VIATICOS (viáticos de vendedores y choferes), C-PEDIDO-REC + C-REPARTO (venta en ruta y reparto). Faltan: C-LISTA-PRECIOS, C-TIPO-CAMBIO, C-COMISION |
| S4 · Venta de unidades | `unit_sales` | Congelado | Inmobiliaria, desarrolladora, lotificadora, autos/seminuevos, maquinaria | C-UNIDADES, C-FICHA-PUB, C-APARTADO, C-VISITA-UNI, C-PERFIL, C-CORRIDA, C-COT, C-DOCS-MES, C-COMISION, C-PLAN-PAGOS; exclusivas C-PROYECTO-UNI y C-MEDIDOR |
| S5 · Seguros y finanzas | `insurance` | Congelado | Brokers y agentes de seguros (después: financieras) | C-CONTR, C-VENCE, C-COBR, C-COT-COMP, C-DOCS-MES, C-PAGO-CLI, C-COMISION, C-EQUIPOS (bien asegurado), N-CASOS (siniestros) |
| **S6 · Servicios con cita** | `appointment_services` | Se da por hecho | Estética, spa, barbería, uñas; consultorios, fisioterapia, psicología, nutrición; veterinarias; ópticas; gimnasios | Ninguna propia por ahora (C-CITA es general). Faltan: C-RECORDAR-VUELTA, C-PAQUETES; consultorios C-EXPEDIENTE |
| S7 · Proyectos y obra | `projects_construction` | Congelado | Remodelación, construcción, eventos | C-PROY, C-HITOS, C-HORAS-COBR (estimadas contra reales), C-GARANT, C-PROMESA, C-CAMPO |
| S8 · Educación | `education` | Congelado | Escuelas, cursos, academias | C-EVENT, C-CONTR (colegiaturas), C-COBR; faltan inscripción y grupos |

La renta (inmuebles, maquinaria, autos) queda fuera: si llega, será su propio sector.

### En el código

`config/kontrolya/capabilities.yml` (clave → ficha corta, `code` = la C-… de aquí), `Kontrolya::Capabilities`,
`Account#capability?`. Las generales llevan `general: true` en `capabilities.yml` y no van en `sectors.yml`. Claves: catalog C-CAT · quotes C-COT · quote_chat C-COT-CHAT · appointments C-CITA ·
field C-CAMPO · maintenance C-MANT · contracts C-CONTR · collections C-COBR · client_tasks C-TCLI · portals C-PORT ·
time C-TIEMPO · projects C-PROY (bandera case_project) · events C-EVENT · equipment C-EQUIPOS · workshop (C-RECEP,
C-MEDIDOR, C-GARANT, C-PROMESA, C-REFAC, C-AG-TALLER) · renewals C-VENCE · included C-BOLSA · billable_hours
C-HORAS-COBR · purchases C-COMPRAS · case_survey C-ENCUESTA-CASO · milestones C-HITOS · obligations C-OBLIG ·
client_documents C-DOCS-MES · client_payments C-PAGO-CLI · client_deadlines C-VENCE-CLI · profitability C-RENTAB · route_sales C-PEDIDO-REC + C-REPARTO (venta en ruta y reparto, 2026-12-01: Flotilla y Rutas en Catálogos; Ruta de hoy,
Pedidos y Repartos en Ventas; Informes › Venta en ruta; pedido = cotización con order_status, fuera de Cotizaciones; liga fija del chofer /chofer/:token que abre y trabaja sin señal; Ruta de hoy guarda en el celular y envía después sin duplicar (client_ref); cruza con C-VIATICOS: gasto por camión, viáticos en liquidación e informe, pedidos como vendido)
· travel_expenses C-VIATICOS (control de viáticos, 2026-12-01: Ventas › Control de viáticos;
choferes = contactos de uso interno; permisos del rol capture_expenses / approve_expenses) · workshop_internal C-TALLER-INT
(taller de uso interno, 2026-12-01: depende de workshop; usa organizations.internal_use, que se marca en Ajustes › Tu empresa ›
Uso interno y saca a esas organizaciones de ventas, cobranza, campañas, embudo y agentes listos).
Una capacidad nueva se agrega ahí (general o no), en su sector de `sectors.yml` si es del sector y aquí, en el
mismo commit.

## 4. Giros × capacidades

✔ la usa (hecha) · ○ la usará (por hacer o parcial) · — no aplica

| Capacidad | Taller | Serv. campo | TI | Contadores | Comercializ. | Unidades | Seguros | Serv. con cita |
|---|:-:|:-:|:-:|:-:|:-:|:-:|:-:|:-:|
| C-CAT / C-COT | ✔ | ✔ | ✔ | ✔ | ✔ | ✔ | ✔ | ✔ |
| C-COT-CHAT | — | — | ○ | — | ○ | — | — | ✔ |
| C-CITA | ○ | — | — | — | — | — | — | ✔ |
| C-CAMPO | — | ✔ | ✔ | — | ○ | ○ | — | — |
| C-MANT | ✔ | ✔ | ○ | — | — | — | — | — |
| C-CONTR | — | ✔ | ○ | ○ | — | ○ | ○ | — |
| C-COBR | — | — | ○ | ○ | ○ | ○ | ○ | — |
| C-TCLI / C-PORT | ✔ | ✔ | ✔ | ○ | — | ○ | ○ | — |
| C-TIEMPO | — | ✔ | ✔ | ○ | — | — | — | — |
| C-PROY | — | — | ✔ | — | — | — | — | — |
| C-EQUIPOS | ✔ | ✔ | ✔ | — | — | — | ○ | — |
| C-MEDIDOR | ✔ | ○ | — | — | — | ○ (autos) | — | — |
| C-RECEP / C-GARANT / C-PROMESA | ✔ | ○ | ○ | — | — | ○ (autos) | — | — |
| C-REFAC / C-COMPRAS | ✔ | ✔ | ✔ | — | ✔ | — | — | — |
| C-AG-TALLER | ✔ | — | ○ | — | — | — | — | — |
| C-BOLSA | — | ✔ | ✔ | ✔ | — | — | — | — |
| C-VENCE | — | ✔ | ✔ | ✔ | — | — | ✔ | — |
| C-HORAS-COBR / C-RENTAB | — | — | ✔ | ✔ | — | — | — | — |
| C-HITOS | — | — | ✔ | — | — | ✔ | — | — |
| C-OBLIG | — | — | — | ✔ | — | — | — | — |
| C-DOCS-MES / C-PAGO-CLI | — | — | — | ✔ | — | ✔ | ✔ | — |
| C-UNIDADES y su grupo (FICHA-PUB, APARTADO, VISITA-UNI, PERFIL, CORRIDA) | — | — | — | — | — | ○ | ○ (PERFIL, CORRIDA) | — |
| C-COMISION | — | — | — | — | ○ | ○ | ○ | — |
| C-PLAN-PAGOS | — | — | — | — | — | ○ | — | — |
| C-COT-COMP | — | — | ○ | — | — | — | ○ | — |
| C-LISTA-PRECIOS / C-PEDIDO-REC | — | — | ○ | — | ○ | — | — | — |
| C-TIPO-CAMBIO | — | — | — | — | ○ | ○ (maquinaria) | — | — |
| C-RECORDAR-VUELTA / C-PAQUETES | ○ (recordar) | — | — | — | — | — | — | ○ |

## 5. Fichas de giro

### Empresa de TI (S1 · Servicio técnico) — 2026-11-29

**Ya tiene (entran sin programar):** C-CAT, C-COT, C-COT-CHAT (cotizar equipos, licencias y servicios); C-CAMPO,
C-MANT (visitas en sitio, rutas, preventivos); C-EQUIPOS, C-RECEP, C-GARANT, C-PROMESA, C-AG-TALLER (reparar
laptops e impresoras); C-CONTR (pólizas y suscripciones); C-TIEMPO; C-PROY (implementaciones); C-TCLI, C-PORT;
N-AGENTES, N-CASOS, N-CONOC (mesa de ayuda con agente de soporte).

**Falta, en este orden:**

| # | Capacidad | Para TI | Otros sectores |
|---|---|---|---|
| 1 | C-VENCE (en Contratos) | Renovar licencias, antivirus, dominios, pólizas | S1 campo, S3 contadores, S6 seguros, S7 |
| 1 | C-BOLSA (en Contratos) | Pólizas de soporte con horas o incidentes | S1 campo, S3, S7 (parecido a paquetes) |
| 2 | C-HORAS-COBR | Consultoría por hora | S3 |
| 2 | C-COMPRAS | Hardware sobre pedido al mayorista | S1 taller (ya como refacciones), S4 |
| 3 | C-HITOS | Cobro de proyectos por anticipo y avance | S5, remodelación, eventos |
| 3 | C-ENCUESTA-CASO (completar) | Calificar el soporte al cerrar | Todo S1, S7 |

**Fuera de este plan (decisión del usuario):** tipo de cambio en USD y licencias por equipo.

## 6. Capacidades que más giros abren (para decidir el orden)

| Capacidad | Giros que la esperan |
|---|---|
| C-VENCE (renovaciones, en Contratos) | TI, contadores, seguros, servicio en campo (+ gimnasios, veterinarias) |
| C-COBR ya hecha, falta conectarla | TI, contadores, comercializadoras, unidades, seguros |
| C-DOCS-MES / C-PAGO-CLI | Contadores, unidades, seguros (+ financieras) |
| C-BOLSA / C-HORAS-COBR | TI, contadores, servicio en campo (+ legales) |
| C-COMISION | Comercializadoras, unidades, seguros |
| C-UNIDADES | Inmobiliaria, desarrolladora, lotes, autos, maquinaria |

## 7. Pendientes de este registro

- Separar el taller en capacidades sueltas (C-RECEP, C-MEDIDOR…) si un giro necesita solo algunas; hoy van juntas
  en `workshop`.
- Giros y recetas (N-GIRO, N-VOCAB): Fase G de Plan-Organizador-Sectores.

- **C-FIRMA-CORREO · Firmas de correo** (2026-12-14): base, sin interruptor (parte de Campañas). Catálogos › Firmas de correo (`EmailSignature`): logo o foto, datos, redes, banner y texto final en 4 diseños. La usan las campañas por correo. Candidatos: agentes listos por correo, cotizaciones por correo, firma personal de cada usuario.
