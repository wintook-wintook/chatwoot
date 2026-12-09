---
key: inicio
title: Inicio, Mi resumen y notificaciones
areas: []
keywords: [como voy, analiza tus conversaciones, como voy con mis conversaciones, esperan tu respuesta, casos que piden algo, mi semana, inicio, mi resumen, mi presupuesto, quien soy, con quien entre, reportes, mis visitas, agenda, calendario, resumen, pantalla de inicio, que tengo hoy, mi dia, notificaciones, avisos, avisos importantes, enterado, no leidas, marcar todo como hecho, ver todo, mi negocio, resumen del negocio, presupuesto, mi capacitacion, capacitacion, probar agentes, probador, logo, mi semana, mis casos, mis conversaciones, esperan tu respuesta, agenda de hoy, lo mas urgente, sla en riesgo, listos para pasar de etapa, promesas de pago, periodo, explicame la semana, al iniciar sesion]
pages: [my_summary, my_day, tasks, notifications, my_summary_rules, calendar, field_route, business_summary, my_budget, budget, task_reports, academy, agent_tester, profile, business_summary_access]
sources:
  - app/javascript/dashboard/views/gestorTickets/home/MySummary.vue
  - app/javascript/dashboard/views/gestorTickets/tasks/MyDayNotices.vue
  - app/javascript/dashboard/routes/dashboard/notifications/components/*.vue
  - app/javascript/dashboard/views/gestorTickets/summary/BusinessSummary.vue
  - app/javascript/dashboard/components/layout/config/sidebarItems/v2/index.js
  - app/services/cases/my_summary.rb
  - app/javascript/dashboard/routes/index.js
reviewed: 2026-12-09
---
## Para qué sirve
Inicio es tu punto de partida: te dice qué tienes que hacer hoy, qué te avisaron y cómo va tu semana, sin buscar en cada pantalla.

## Dónde está
- Inicio, el primer ícono del menú de la izquierda. El logo de tu empresa, arriba a la izquierda, también lleva a Inicio.
- Su menú tiene: «Mi resumen», «Agenda» (el calendario, si tu empresa lo tiene; también está el atajo «Calendario» arriba), «Mis visitas», «Mi negocio» (solo si te toca), «Mi presupuesto» (tus metas y tu avance; si eres Administrador o Supervisor está en Ventas › Presupuesto), «Reportes» (Mis visitas y Reportes estaban en Agenda; los ves si tienes Agenda), «Mi capacitación», «Construye tu Kontrolya con Dali» (solo el Administrador; antes estaba en Ajustes) y «Probar agentes». Ya no hay «Agenda» en el menú principal: todo eso quedó aquí.
- Si tienes avisos sin leer, el número sale sobre el ícono de Inicio y en la pestaña «Notificaciones».

## Cómo se hace
### Ver Mi resumen
1. Entra a Inicio › Mi resumen ([[my_summary]]). Arriba sale tu saludo («Buenos días, …»), «Esto es lo que tienes para hoy.», una línea con quién entró (nombre, correo, rol y cuenta), el botón «Mi capacitación · N de M» y sus pestañas: «Mi día», «Tareas», «Notificaciones» y «Cómo voy». Abre en «Mi día».
2. Arriba de Mi día, solo si hay algo, salen dos avisos:
   - «Esperan tu respuesta: N»: tus conversaciones abiertas que esperan que contestes; te lleva a Conversaciones.
   - «Casos que piden algo: N»: ábrelo para ver «Mis casos»: «Con SLA en riesgo o vencido», «Listos para pasar de etapa» (terminaron las tareas obligatorias de su etapa; algunos piden documentar antes) y «Promesas de pago de esta semana». Clic en uno abre el caso.
3. Ya no hay pestaña «Resumen»: repetía Mi día (lo más urgente y la agenda de hoy).

### Trabajar Mi día desde Inicio
1. «Mi día» trae tus pendientes en el orden sugerido, «Mi orden de hoy», la agenda de hoy, «Hecho hoy» y, si hay, «Tienes N avisos importantes» (clic en un aviso abre su caso o conversación; «Enterado» lo marca como leído). Las demás vistas de tareas (Mías, Que se repiten, No asignadas y Todas) están en la pestaña «Tareas».
2. Ahí puedes terminar tareas o pasarlas a mañana sin salir de Inicio. Al picar una tarea de un caso, se abre dentro del caso (si se repite, en su pestaña «Tareas que se repiten»). Los detalles están en la guía de la Agenda.

### Cómo voy
1. Pulsa la pestaña «Cómo voy».
2. Arriba, «Mi semana»: casos resueltos, tareas hechas y ventas ganadas de lunes a hoy, contra los mismos días de la semana pasada («semana pasada: N»). «ventas ganadas» solo sale si hay alguna. Solo cuenta lo tuyo.
3. Luego, «Analiza tus conversaciones con Dali»: abre Informes › Conversaciones › Análisis de conversaciones ([[conversation_analysis]]) con tus propias conversaciones: tus números, lo que haces bien, lo que puedes mejorar (con el mensaje que pudiste escribir) y las ventas que se te escapan. Detalle en la guía [[informes]].
4. Abajo, las Reglas de uso: cómo vas tú (o el equipo, si tu rol lo deja ver). Detalle en la guía [[reglas_de_uso]].

### Revisar notificaciones
1. Pulsa la pestaña «Notificaciones» ([[notifications]]) (muestra cuántas tienes sin leer).
2. Haz clic en una notificación: se marca como leída y abre la conversación o el caso al que se refiere.
3. Para dejarlas todas como leídas, pulsa «Marcar todo como hecho» (solo sale si tienes alguna sin leer).
4. Van de 15 en 15; abajo cambias de página. Sin ninguna, dice «No hay notificaciones».

### Mi negocio
1. Entra a Inicio › Mi negocio ([[business_summary]]).
2. Es la foto de toda la empresa: «Lo que necesita tu atención», ventas, soporte, órdenes, proyectos, conversaciones y personas, comparado con el periodo anterior.
3. Arriba a la derecha eliges el «Período»: «Este mes», «Mes pasado», «Este trimestre», «Trimestre pasado», «Este año», «Año pasado» o «Personalizado» (con «Desde» y «Hasta»).
4. «Explícame la semana» le pide a Dali un resumen de esas cifras. El detalle está en la guía de Informes.

### Mi presupuesto
Inicio › Mi presupuesto ([[my_budget]]) muestra tus metas de venta y tu avance (solo lo tuyo, sin capturar). Si eres Administrador o Supervisor no sale aquí: ves el de todos en Ventas › Presupuesto. Detalle en la guía [[presupuesto]].

### Mi capacitación
Inicio › Mi capacitación ([[academy]]) tiene tus lecciones y ejercicios, que la plataforma revisa sola. El detalle está en la guía [[academia]].

### Construye tu Kontrolya con Dali
Inicio › Construye tu Kontrolya con Dali ([[crm_builder]]), debajo de Mi capacitación, es Dali · Constructor: le platicas de tu negocio y te propone cómo armar o ampliar tu cuenta (etapas, catálogos, productos, preguntas frecuentes, etiquetas, contratos, campañas en borrador, agentes…); el Administrador revisa y lo construye. Solo lo ve el Administrador. Detalle en la guía [[constructor_crm]].

### Probar agentes
Inicio › Probar agentes ([[agent_tester]]) es para platicar como cliente con un agente IA «En prueba», sin WhatsApp, y marcar con 👎 lo que contestó mal. Solo salen los agentes que alguien puso «En prueba». El detalle está en la guía [[probador_agentes]].

## Dudas frecuentes
- ¿Puedo entrar directo a otra pantalla al iniciar sesión? Sí: en tu perfil (Configuración de Perfil), en «Al iniciar sesión, ir a», elige «Inicio (Mi resumen)», «Conversaciones» o «Mi día».
- No veo «Esperan tu respuesta», «Casos que piden algo» o «ventas ganadas»: si no tienen nada, no se muestran.
- ¿Dónde quedó la pestaña «Resumen»? Se quitó porque repetía Mi día; lo que solo tenía ella está arriba de Mi día y en «Cómo voy».
- Mis números de la semana solo cuentan lo tuyo, no lo del equipo.
- Si tu empresa no usa casos, Inicio no aparece y el logo lleva a Conversaciones.
- Me dice «No tienes acceso al Resumen del negocio. Pídeselo a un administrador.»: tu rol no lo ve; el administrador te lo da en Ajustes › Casos y etapas › Resumen del negocio: acceso ([[business_summary_access]]).

## Quién puede
- Mi resumen, Mi día y Notificaciones: todos; cada quien ve lo suyo. Quien ve la Agenda de todos (Administrador, Supervisor) puede ver el Mi día de otra persona en Inicio › Mi resumen › Mi día, con «Día de:».
- Mi negocio: el Administrador, los roles que ven todos los Informes (como Supervisor y Consulta) y las personas que el administrador autorice en Ajustes › Casos y etapas › Resumen del negocio: acceso.
- Mi presupuesto: quien no ve el presupuesto de todos (Vendedor, Técnico, Consulta); cada quien ve solo lo suyo. El Administrador y quien tiene Ventas en «Todo» o «Ver» (como el Supervisor) lo ven en Ventas › Presupuesto.
- Mis visitas y Reportes: quien tiene el área Agenda. Agenda (el calendario): todos, si tu empresa tiene el calendario activado.
- Mi capacitación: todos; cada quien ve lo de su rol. «Configura tu cuenta» solo los administradores.
- Construye tu Kontrolya con Dali: solo el Administrador.
- Probar agentes: todos pueden probar, dar 👎 y guardar pruebas. Aplicar correcciones, lotes y bitácora: solo quien puede cambiar agentes.
