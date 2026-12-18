---
key: informes
title: Informes y dashboards
areas: [reports]
keywords: [tablero de control, tableros de control, semaforo, sin atender ahora, nunca le han contestado, cuanto lleva esperando, informe, tiempo tipico, mediana, contestadas a tiempo, menos de 5 minutos, contesto la ia, esperando ahora, cuanto tardamos en contestar, quien deja clientes sin respuesta, como atiende cada persona, primera respuesta dias, rentabilidad, venta en ruta, efectividad por vendedor, repartos por chofer, calificaciones, informes, reporte, reportes, dashboard, dashboards, metricas, estadisticas, resumen del negocio, mi negocio, dashboard de ventas, dashboard de servicio, dashboard de clientes, dashboard de campanas, en vivo, por usuario, por agente, por equipo, por bandeja, por etiqueta, csat, satisfaccion, encuesta, calificacion, bot, tiempo de respuesta, tiempo de primera respuesta, tiempo de resolucion, tiempo de espera del cliente, resoluciones, transferencias, notificaciones, descargar, descargar informe, csv, exportar informe, horas laborales, agrupar por, duracion, periodo, rango de fechas, trafico de conversaciones, mapa de calor, desatendidas, no asignadas, estado del usuario, explicame la semana, analisis de conversaciones, analisis por usuario, analisis por vendedor, como voy, como vende, evaluar vendedor, comparar vendedores, comparar al equipo, retroalimentacion, lo que necesita tu atencion, quien esta vendiendo, metricas de soporte, metricas de ordenes, metricas de proyectos, sla vencidos, cumplimiento sla]
pages: [conversation_analysis, control_boards, profitability, route_sales_report, case_ratings, reports, reports_live, reports_conversations, reports_agents, reports_inboxes, reports_labels, reports_teams, reports_bot, reports_csat, business_summary_report, business_summary, business_summary_access, service_dashboard, pipeline, clients_dashboard, my_summary]
sources:
  - app/javascript/dashboard/routes/dashboard/settings/reports/*.vue
  - app/javascript/dashboard/routes/dashboard/settings/reports/reports.routes.js
  - app/javascript/dashboard/routes/dashboard/settings/reports/constants.js
  - app/javascript/dashboard/routes/dashboard/settings/reports/components/**/*.vue
  - app/javascript/dashboard/components/layout/config/sidebarItems/reports.js
  - app/javascript/dashboard/i18n/locale/es/report.json
  - app/javascript/dashboard/views/gestorTickets/summary/BusinessSummary.vue
  - app/javascript/dashboard/views/gestorTickets/Metrics.vue
  - app/javascript/dashboard/views/gestorTickets/workOrder/WorkOrderMetrics.vue
  - app/javascript/dashboard/views/gestorTickets/project/ProjectMetrics.vue
  - app/controllers/api/v2/accounts/case_reports_controller.rb
  - app/builders/v2/reports/cases/business_summary_builder.rb
  - app/policies/report_policy.rb
  - app/models/case_setting.rb
  - app/javascript/dashboard/components/layout/config/sidebarItems/v2/index.js
  - app/services/reports/attention_rules.rb
  - app/services/reports/attention_by_user.rb
  - app/services/reports/typical.rb
reviewed: 2026-12-17
---
## Para qué sirve
Informes junta en un solo menú la foto del negocio, los dashboards de cada área y el detalle de cómo se atienden las conversaciones.

## Dónde está
En el menú Informes, en este orden:
- Resumen del negocio ([[business_summary_report]]): la foto de toda la empresa. Es la misma pantalla que Inicio › Mi negocio.
- Dashboard de ventas ([[pipeline]]): cómo van las oportunidades (es el mismo «Dashboard» de Ventas › Oportunidades).
- Dashboard de servicio ([[service_dashboard]]): los casos de servicio (el mismo «Dashboard» de Servicio › Casos). Abre la última clase de servicio que usaste (Soporte, si no has usado otra).
- Venta en ruta ([[route_sales_report]], solo con el módulo «Venta en ruta y reparto»): efectividad por vendedor y repartos por chofer. Detalle en la guía [[venta_en_ruta]].
- Calificaciones ([[case_ratings]]): lo que calificaron los clientes al cerrar sus casos. Detalle en la guía [[calificaciones]].
- Tableros de control ([[control_boards]]): tus tableros con semáforo, metas, avisos y propuestas; se arman con Dali en el Constructor. Detalle en la guía [[tablero_control]].
- Rentabilidad ([[profitability]]): lo que te deja cada cliente, ingreso contra horas por costo. Detalle en la guía [[rentabilidad]].
- Dashboard de clientes ([[clients_dashboard]]): prospectos y clientes.
- Dashboard de campañas ([[campaigns_dashboard]]): los seguimientos de los Agentes IA (el mismo de Campañas › Dashboard).
- Conversaciones (se despliega): primero Análisis de conversaciones ([[conversation_analysis]]: Dali lee una muestra de conversaciones y te dice de qué hablan, quejas, ventas que se escapan y clientes molestos; detalle abajo), luego En vivo ([[reports_live]]), Conversaciones ([[reports_conversations]]), Por usuario ([[reports_agents]]), Por equipo, Por bandeja, Por etiqueta y Satisfacción (CSAT).
Al pulsar Informes en el menú principal se abre En vivo. Los dashboards de ventas y de servicio solo salen si tu empresa usa casos; Análisis de conversaciones, a quien ve Mi negocio; Por equipo, solo si la cuenta tiene equipos; Por etiqueta, solo si tiene etiquetas; Satisfacción (CSAT), solo si alguna bandeja manda la encuesta. «Bot» ya no sale en el menú: medía el bot de Chatwoot, no los agentes de IA de Kontrolya (lo que contestan los agentes de IA sale en Conversaciones y Por usuario).

## Qué contesta cada uno
- Resumen del negocio: lo que necesita atención hoy y cómo van ventas, soporte, órdenes, proyectos y conversaciones en el período. Detalle abajo.
- Dashboard de ventas: cuánto se vendió y qué hay en juego. Detalle en la guía [[dashboard_ventas]].
- Dashboard de servicio: cómo van los casos de Soporte, Órdenes o Proyectos. Detalle abajo.
- Dashboard de clientes: cuántos prospectos y clientes hay, cuántos llegaron por mes, la conversión a cliente y los días de prospecto a cliente. Detalle en la guía [[dashboard_clientes]].
- Rentabilidad: qué clientes te dejan y cuáles te cuestan (contratos y horas cobrables contra horas dedicadas × costo por hora).
- Venta en ruta: visitas, pedidos y su efectividad por vendedor (con los motivos de «no compró»), entregas y diferencias de efectivo por chofer y, con Control de viáticos, lo gastado.
- Dashboard de campañas: seguimientos por estado, por canal y por Agente IA, embudo de intención, citas próximas y seguimientos vencidos. Se filtra por fechas, canal, Agente IA y estado.
- En vivo: cómo están las conversaciones en este momento.
- Conversaciones: las cifras de todas las conversaciones del período.
- Por usuario, Por equipo, Por bandeja y Por etiqueta: las mismas cifras de una persona, equipo, bandeja o etiqueta.
- Satisfacción (CSAT): las respuestas a la encuesta de satisfacción.
- Bot: lo que atendió el bot.

## Cómo se hace
### Ver un informe
1. Abre Informes en el menú de la izquierda.
2. Elige el informe. Para los de conversaciones, despliega «Conversaciones».
3. Donde los haya, ajusta el periodo y los filtros arriba de la pantalla. Las cifras se recalculan solas al cambiarlos.

### Usar el Resumen del negocio
1. Entra a Informes › Resumen del negocio (o Inicio › Mi negocio).
2. Arriba a la derecha elige el «Período»: «Este mes» (el que sale primero), «Mes pasado», «Este trimestre», «Trimestre pasado», «Este año», «Año pasado» o «Personalizado» («Desde» y «Hasta»). Debajo del título dice el rango y «comparado con» el período anterior; cada cifra trae su flecha contra ese período.
3. «Lo que necesita tu atención»: promesas de pago vencidas, conversaciones sin atender, casos de soporte con SLA vencido, visitas vencidas sin realizar, proyectos atrasados y oportunidades con el cierre estimado vencido. «Ver» te lleva a la lista con el mismo número: los casos abren con el filtro «Sin uso interno» (lo de tu propia empresa no cuenta aquí; quítalo para verlo), el cierre vencido además con «Sin compromiso» (las comprometidas van en promesas) y las conversaciones en la pestaña «Todas». Si no hay nada dice «Nada urgente: todo al día.».
4. «Explícame la semana»: Dali te cuenta cómo va el negocio en tres partes, «Va bien», «Preocupa» y «Hoy haría», solo con las cifras de la pantalla. «Volver a explicar» lo rehace.
5. Bloques por área, solo de las clases de caso que usa tu empresa: «Ventas · ¿cuánto vendimos y cuánto entra?» (Vendido, Tasa de cierre, Entra esta semana, Entra este mes, En juego), «Soporte · ¿estamos atendiendo bien?» (Casos abiertos, SLA vencido, Primera respuesta, Satisfacción), «Órdenes de trabajo · ¿cumplimos en campo?» (Órdenes abiertas, Visitas vencidas, Terminadas a tiempo, Esperando conformidad) y «Proyectos · ¿van a tiempo?» (Proyectos abiertos, Atrasados, En riesgo, Sobre presupuesto). Las tarjetas con una flechita abren la lista con esos mismos casos (Vendido, Entra esta semana, En juego, Casos abiertos, SLA vencido, Visitas vencidas, Esperando conformidad, Atrasados, Sin atender ahora…). «Vendido» junta las oportunidades ganadas y las cotizaciones aceptadas sin oportunidad. «Ver los números →» abre el dashboard de esa área.
6. «Conversaciones · ¿cómo estamos atendiendo por chat?» (si la cuenta tiene bandejas): Conversaciones nuevas, Sin atender ahora, Primera respuesta, Tiempo de resolución, Satisfacción, «Por canal» y «¿De qué hablan? (etiquetas más usadas)».
7. «Ver el análisis de conversaciones con Dali →»: lleva a Informes › Conversaciones › Análisis de conversaciones (abajo).
8. Al final: «¿Quién está vendiendo?» (los que más ganaron) y «¿Quién tiene más cosas vencidas?».

### Análisis de conversaciones con Dali
1. Entra a Informes › Conversaciones › «Análisis de conversaciones» (el primero del grupo) ([[conversation_analysis]]). Quien ve Mi negocio (administradores, Supervisor, Consulta y a quienes autoricen) analiza al equipo o a cualquier persona; los demás entran desde Inicio › Mi resumen › «Cómo voy» › «Analiza tus conversaciones con Dali» y solo ven las suyas.
   - Arriba, sin pulsar nada, está «Sin atender ahora»: las conversaciones abiertas donde el cliente escribió y nadie le ha contestado (la respuesta de un agente de IA sí cuenta), agrupadas en «Más de 1 día esperando», «Más de 1 hora esperando», «Más de 5 minutos esperando» y «Recién llegadas (menos de 5 min)» (esta última cerrada; ábrela con un clic en su título). Cada una trae #número (abre la conversación), cliente, bandeja, responsable, cuánto lleva esperando, «Se avisó» o «Escalada» si la bandeja tiene escalamiento ([[bandejas_integraciones]]) y, si nunca ha tenido respuesta, «Nunca le han contestado». Es al momento y sin IA (no cuesta tokens); «Actualizar» lo vuelve a leer y «Ver todas en Conversaciones» abre la vista «No atendidas». Sigue al «Usuario»: con una persona, solo las suyas; quien no ve Mi negocio solo ve las suyas.
2. Elige el «Usuario»: «Todo el equipo», «Comparar al equipo» o una persona (quien no ve Mi negocio no elige: ve «Tus conversaciones»).
3. Elige el «Enfoque»: «Ventas» (por omisión), «Atención a clientes» o «Soporte»; cambia lo que Dali revisa.
4. Elige el «Período» («Últimos 7 días», «Últimos 30 días», «Este mes» o «Mes pasado») y cuántas conversaciones lee («Conversaciones:», 100 por omisión, de 10 a 150) y pulsa «Analizar» (puede tardar hasta un minuto).
5. Lo que sale:
   - **Todo el equipo:** «¿De qué nos están hablando?», «Quejas que se repiten», «Ventas que se escapan (sin oportunidad)» y «Clientes molestos».
   - **Una persona:** sus números (conversaciones, sin respuesta, primera respuesta, oportunidades creadas y ganadas; salen del sistema, sin IA), «Punto por punto» con semáforo (verde lo hace bien, amarillo a veces, rojo no lo hace), «Lo que hace bien», «Lo que puede mejorar» con «Pudo decir: …» (el mensaje que pudo escribirle al cliente), sus ventas que se escapan y clientes molestos.
   - **Comparar al equipo:** una tarjeta por persona (hasta 8, las que más conversaciones tuvieron) con sus números, el semáforo, su «Fortaleza» y lo que tiene «A mejorar», y arriba lo que se repite en todo el equipo. Antes de analizar te dice cuántas conversaciones de cada quien va a leer. «Ver a detalle» analiza a esa persona.
   - Puntos de Ventas: contesta rápido, pregunta qué necesita, pide el siguiente paso (cotización, cita, pago), maneja objeciones de precio y da seguimiento. Atención a clientes: rapidez, resuelve, explica claro, tono y seguimiento. Soporte: entiende el problema, resuelve, escala a tiempo, pasos claros y tono.
6. Cada #número abre su conversación. Solo lee conversaciones con clientes (no el chat interno del equipo). Cuesta tokens, por eso es a pedido; si cambias algo te avisa y «Analizar de nuevo» lo rehace.
7. También se lo puedes pedir a Dali: «dame un análisis de las conversaciones», «analiza a Juan», «¿cómo vende Ana este mes?», «compara a mis vendedores», «¿cómo voy?» o «analiza mis conversaciones». Contesta con los mismos permisos: quien no ve Mi negocio solo puede pedir el suyo.

### Usar el Dashboard de servicio
1. Entra a Informes › Dashboard de servicio. Arriba eliges la clase (Soporte, Órdenes o Proyectos) y el tipo de caso («Todos los tipos»).
2. Filtra por responsable («Todos los responsables»; en Órdenes, «Todos los técnicos»), por equipo («Todos los equipos») y por período (igual que en el Resumen del negocio; abre en «Este mes»).
3. Soporte: Volumen (Casos en el período, Casos activos, Resueltos en el período, Reabiertos), SLA (SLA vencidos, SLA en riesgo, Cumplimiento SLA), Tiempos de atención (Tiempo promedio resolución, 1ª respuesta promedio), Calidad (CSAT; con ITIL también Problemas abiertos y Cambios pendientes), la gráfica «Creados vs resueltos (diario)» y gráficas Por estado, Por tipo, Por prioridad, Estado SLA, Por categoría, Por servicio afectado y Por responsable.
4. Órdenes: Abiertas, Visitas vencidas, Cumplimiento, Horas real vs. estimado, Retrabajos, Materiales facturables, A la primera y Calificación del cliente; «Puntualidad de lo terminado», «Abiertas por etapa» y tablas por técnico y por tipo.
5. Proyectos: Abiertos, Hitos vencidos, Horas usadas del presupuesto y Entregas a tiempo; «Salud de los abiertos» (En tiempo, En riesgo, Atrasado, Sin fechas), «Abiertos por fase» y tablas por responsable y por tipo.
6. En Órdenes y Proyectos, «Ver tabla» / «Ver gráfica» cambia cómo se ve cada bloque. Lo abierto es foto de hoy; lo terminado cuenta por el día en que se terminó dentro del período.

### Ver En vivo
1. Entra a Informes › Conversaciones › En vivo. No tiene filtros: es el momento actual.
2. «Conversaciones abiertas»: Abiertas, Desatendidas, No asignadas y Pendientes. Cada número es una liga: te lleva a Conversaciones con ese filtro ya puesto, en la pestaña «Todas» (Desatendidas → la vista «No atendidas» con las abiertas; Abiertas y Pendientes → todas con ese estado; No asignadas → la pestaña «No asignadas» con las abiertas).
   - «Desatendidas»: abiertas donde el cliente escribió y nadie le contestó después, o donde el agente de IA lo pasó a una persona y ninguna persona le ha contestado («te paso con un asesor» no cuenta como respuesta). Cuenta como respuesta cualquier mensaje que le mandamos: una persona, un agente de IA o bot, o desde el teléfono. No cuentan las notas privadas, las respuestas automáticas de una automatización ni los mensajes de campaña. Si el cliente vuelve a escribir, vuelve a quedar desatendida. Es la misma regla del filtro «Desatendidas» en Conversaciones. Una conversación que empezamos nosotros y el cliente no ha contestado no está desatendida.
3. «Estado del usuario»: cuántos están En línea, Ocupado y Desconectado.
4. «Tráfico de conversaciones»: un mapa por día y hora de los últimos 7 días. «Descargar informe» baja ese tráfico en un archivo.
5. «Conversaciones por usuarios»: cada usuario con sus conversaciones abiertas y desatendidas, y su estado.

### Ver Conversaciones, Por usuario, Por equipo, Por bandeja o Por etiqueta
1. En Por usuario, Por equipo, Por bandeja y Por etiqueta elige primero a quién ver: «Seleccionar usuario», «Seleccionar equipo», «Seleccionar bandeja de entrada» o «Seleccionar etiqueta» (sale el primero de la lista ya elegido). Conversaciones es de toda la cuenta.
2. Elige el periodo («Duración»): «Últimos 7 días» (el que sale primero), «Últimos 30 días», «Últimos 3 meses», «Últimos 6 meses», «Último año» o «Rango de fechas personalizado» (elige las fechas en «Seleccionar rango de fechas» y pulsa «Aplicar»).
3. «Agrupar por» (Día, Semana, Mes o Año, según el periodo) cambia cómo se dibujan las gráficas. Con «Últimos 7 días» no sale: va por día.
4. «Horas laborales» encendido cuenta los tiempos solo dentro del horario de atención de la bandeja; las bandejas sin horario cuentan de lunes a viernes de 9 a 6.
5. Arriba de las gráficas (Conversaciones, Por usuario, Por equipo, Por bandeja y Por etiqueta): «Contestadas en menos de 5 min» y «Contestadas en menos de 1 hora» (por ciento de las respuestas del equipo; verde 80 % o más, amarillo 50 a 79 %, rojo menos) y «Contestó la IA» (cuántas respuestas dieron los agentes de IA y cuánto tardan; no sale al ver a un usuario).
6. Ves «Conversaciones», «Mensajes recibidos», «Mensajes enviados», «Primera respuesta (tiempo típico)», «Resolución (tiempo típico)», «Cantidad de resoluciones» y «Espera del cliente (tiempo típico)», cada uno con su gráfica y su cambio contra el periodo anterior. Los tiempos salen en s, min, h o días.
7. Cómo se miden (desde 2026-12-07):
   - Tiempo típico: la mitad de las respuestas fueron más rápidas (la mediana). Ya no es promedio: una sola conversación que tardó semanas no descompone el número.
   - Primera respuesta: desde el primer mensaje del cliente. Si la conversación la empezamos nosotros (campaña, aviso, reporte de servicio, reparto) no cuenta como primera respuesta; cuando el cliente contesta, lo que tardemos cuenta como espera del cliente.
   - Lo que contestan los agentes de IA va aparte («Contestó la IA»): ya no se le cuenta a la persona con cuyo usuario se guardan sus mensajes.
   - Resolución: desde que el cliente volvió a escribir, no desde que se creó la conversación (en WhatsApp la misma se reabre por meses).
   - El chat interno del equipo no cuenta en ningún informe de conversaciones (ni en En vivo).
8. El botón verde de arriba baja un archivo CSV del periodo: «Descargar informes de usuarios» (en Conversaciones y Por usuario), «Descargar informes del equipo», «Descargar informes de bandejas de entrada» o «Descargar informes de etiquetas». Trae a todos (todos los usuarios, equipos…), no solo al que elegiste.

### Ver cómo atiende cada persona (Por usuario)
1. Entra a Informes › Conversaciones › Por usuario. Arriba sale «Cómo atiende cada persona»: una tabla de todo el equipo. Elige «Últimos 7/30/90 días» y, si quieres, «Horas laborales».
2. Columnas: «Persona», «Conversaciones» (con clientes, con movimiento en el periodo), «Esperando ahora» (sus conversaciones abiertas en que el cliente espera respuesta; en rojo si hay), «Primera respuesta» y «Respuesta» (tiempos típicos), «En menos de 5 min» (por ciento de sus respuestas, con color), «Oportunidades» y «Ganadas».
3. El renglón «Agentes IA» trae lo que contestó la IA (cuántas respuestas y cuánto tarda); abajo, «Todo el equipo» con los totales.
4. «Analizar con Dali» (si ves Mi negocio) abre el Análisis de conversaciones con esa persona ya elegida.
5. Abajo siguen las gráficas de una persona («Seleccionar usuario»), como antes.
Son los mismos números que usa el análisis por usuario y los que contesta Dali («¿cuánto tardamos en contestar?»).

### Ver Satisfacción (CSAT)
1. Entra a Informes › Conversaciones › Satisfacción (CSAT).
2. Filtra por periodo (las mismas opciones), «Elegir usuarios» (puedes elegir varios), «Seleccionar bandeja de entrada», «Seleccionar equipo» (si la cuenta usa equipos) y calificación (de «Pobre» a «Excelente»).
3. Arriba: «Total de respuestas», «Puntuación de satisfacción» (respuestas positivas entre el total) y «Tasa de respuesta» (respuestas entre encuestas enviadas), con la barra de cómo se reparten las calificaciones.
4. La tabla trae cada respuesta: «Contacto», «Responsable», «Calificación», «Comentario de retroalimentación» y el número de la conversación (lo pulsas para abrirla). Van de 25 en 25. Si no hay: «No hay respuestas disponibles de la encuesta de CSAT.».
5. «Descargar informes de CSAT» baja un CSV con los filtros puestos.

### Ver el Bot
1. Ya no sale en el menú (medía el bot de Chatwoot). Si alguien llega a la pantalla, filtra por periodo y «Agrupar por».
2. Ves «N.º de conversaciones» (las que atendió el bot), «Total de respuestas», «Tasa de resolución» (las que resolvió solo) y «Tasa de transferencia» (las que pasó a una persona), y las gráficas «Cantidad de resoluciones» y «Cantidad de transferencias».

### Pedir una cifra rápida
1. Pregúntale al asistente, por ejemplo «¿cuánto vendimos este mes?».
2. Te contesta con las cifras que tu rol puede ver.

## Límites
- En vivo no se puede ver de fechas pasadas; para eso usa Conversaciones.
- Bot y Satisfacción (CSAT) no tienen «Horas laborales»; CSAT tampoco «Agrupar por», y Bot no tiene botón de descarga.
- «Explícame la semana» y el «Análisis de conversaciones con Dali» se encienden o apagan en Ajustes › Casos y etapas › Inteligencia artificial ([[case_ai]]); el análisis además necesita la integración de OpenAI.

## Dudas frecuentes
- No veo Informes en el menú: tu rol no tiene el área Informes. Pídeselo a tu administrador.
- No veo el Resumen del negocio: lo ven el Administrador y los roles con Informes; a alguien más se le da en Ajustes › Casos y etapas › Resumen del negocio: acceso ([[business_summary_access]]) (esa persona lo ve en Inicio › Mi negocio). Sin acceso sale «No tienes acceso al Resumen del negocio. Pídeselo a un administrador.».
- ¿Por qué no sale el bloque de Órdenes o Proyectos? El Resumen solo muestra las clases de caso que tu empresa usa (que tienen al menos un tipo de caso).
- La gráfica dice «No hemos recibido suficientes puntos de datos…»: no hay datos en ese periodo; prueba uno más largo.
- ¿Por qué antes la primera respuesta decía días? Se medía desde que se creó la conversación, aunque el cliente nunca hubiera escrito, y era promedio. Desde 2026-12-07 se mide desde el mensaje del cliente, es el tiempo típico y la IA va aparte; los últimos 90 días se recalcularon con la regla nueva.
- ¿Por qué cambió el número de conversaciones? Ya no cuenta el chat interno del equipo.
- ¿En vivo no cuadra con el chat? Desde 2026-12-08 sí: «Abiertas» y «No asignadas» de En vivo son las mismas que «Todas» y «No asignadas» del chat (para quien ve todas las bandejas). El chat interno ya no se cuenta en esas pestañas: tiene su sección «Chat interno» (y sale en Menciones si te mencionan).
- No veo Por equipo, Por etiqueta o Satisfacción: salen solo si la cuenta tiene equipos, etiquetas o la encuesta de satisfacción prendida en alguna bandeja.
- Lo que se hizo en cada tarea no está aquí: está en Inicio › Reportes ([[task_reports]]).
- Tus avisos están en Inicio › Mi resumen, pestaña «Notificaciones».

## Quién puede
Entran el Administrador y los roles con Informes en «Todo» o «Ve todo (sin cambiar)». Por omisión son el Supervisor y Consulta; Vendedor y Técnico / Soporte no. Quien entra a Informes ve las cifras de toda la empresa. Los dashboards de ventas y de servicio también los abre quien tiene acceso a Ventas o a Servicio; si ese rol solo ve «lo suyo» (y no tiene Informes), ve solo sus números.
