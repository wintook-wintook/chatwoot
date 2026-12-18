---
key: proyectos
title: Proyectos (trabajo por fases)
areas: [service]
keywords: [proyecto, proyectos, nuevo proyecto, crear proyecto, fases, fase, planeacion, ejecucion, entrega, pausado, fecha objetivo, inicio, presupuesto, horas presupuestadas, avance, porcentaje de avance, atrasado, atrasados, en riesgo, hito, hitos, es un hito del proyecto, casos del proyecto, ligar caso al proyecto, quitar del proyecto, linea de tiempo, cerrar proyecto, resumen de cierre, metricas de proyectos, dashboard de proyectos, entregas a tiempo, proyecto desde oportunidad]
pages: [service_cases, case, service_dashboard, case_types]
sources: [app/javascript/dashboard/views/gestorTickets/project/*.vue, app/javascript/dashboard/helper/caseProject.js, app/javascript/dashboard/views/gestorTickets/CaseTicketInternalModal.vue, app/javascript/dashboard/views/gestorTickets/TicketDetail.vue, app/views/public/client_portals/show.html.erb]
reviewed: 2026-12-17
---
## Para qué sirve
Un proyecto es un trabajo largo con un cliente que avanza por fases (Planeación, Ejecución, Entrega…), con fecha de inicio, fecha objetivo, presupuesto de horas y de dinero, y su avance en %. Puede juntar órdenes de trabajo y tickets de Soporte («Casos del proyecto») e hitos. Viene para todas las cuentas (es de base). Lo común a todos los casos (crear, pestañas, cambiar de etapa, reabrir) está en la guía de casos.

## Dónde está
- Servicio › Casos, clase «Proyectos», en Lista, Tablero o Dashboard ([[service_cases]]).
- Dentro del proyecto, «Más ▾» › «Proyecto» (fechas, presupuesto, avance y línea de tiempo) y «Casos del proyecto».
- Los tipos de proyecto se crean en Catálogos › Casos y servicio › Tipos de caso ([[case_types]]), con clase «Proyecto».

## Cómo se hace
### Crear un proyecto
1. En Servicio › Casos elige «Proyectos» y pulsa «+ Proyecto».
2. Llena tipo, cliente y título como en cualquier caso. Si eliges la organización y no un contacto, el proyecto queda de la organización (no interno) y el contacto se liga después con «Ligar contacto» en el encabezado. Además: «Inicio», «Fecha objetivo», «Horas presupuestadas», «Presupuesto» y «Avance» %.
3. Pulsa «Crear proyecto».
También se crea en la página de la organización ([[organizations]]), pestaña «Servicio» › «Casos» › «Nuevo caso» (con la organización ya elegida).
Y nace desde una oportunidad ganada: pulsa «Crear proyecto». Toma el cliente, la conversación, el asunto y la descripción de la oportunidad y queda ligado a ella.

### Llevar los datos del proyecto
1. Abre el proyecto y entra a «Más ▾» › «Proyecto».
2. Cambia «Inicio», «Fecha objetivo», «Horas presupuestadas», «Presupuesto» o «Avance» y pulsa «Guardar» («Descartar» los deja como estaban).
3. Arriba ves «Casos terminados», «Hitos hechos», «Horas reales / presupuesto» y «Horas estimadas (sus casos)».
4. Abajo, la «Línea de tiempo»: del inicio a la fecha objetivo, con la marca de «Hoy», los hitos y los casos con fecha (Hecho, Vencido o Pendiente). Clic en un caso lo abre.

### Cómo se calcula el avance
- Mientras el proyecto no tenga casos ni hitos, el avance se captura a mano.
- Con casos o hitos, se calcula solo («… de … casos e hitos terminados») y el campo se bloquea.
- Las horas reales son la suma de sus órdenes de trabajo.

### Marcar un hito
1. En el proyecto, Pendientes › «Tareas», crea una tarea.
2. Marca «Es un hito del proyecto» (cuenta para el avance). En la lista sale con la marca «Hito».

### Juntar órdenes y tickets en el proyecto
1. Entra a «Más ▾» › «Casos del proyecto».
2. «Crear caso»: elige un tipo de Orden de trabajo o de Soporte, ajusta el título y pulsa «Crear dentro del proyecto» (toma el cliente del proyecto; si el proyecto es solo de la organización, el caso también queda de ella).
3. «Ligar caso existente»: busca por folio o asunto y elige la orden o el ticket.
4. Para sacarlo, pulsa «Quitar del proyecto»: el caso no se borra.

### Encontrar proyectos
1. En la Lista elige «Míos», «No asignados» o «Todos» y la fase: Abiertos, Planeación, Ejecución, Pausados, Entrega, Cerrados o Cancelados.
2. En «Filtros»: Fecha («Fecha objetivo», «Alta» o «Cerrado el»), Prioridad, Responsable y Uso interno.
3. El aviso rojo «Atrasados (N)» deja solo los abiertos con la fecha objetivo ya pasada.
La lista muestra la «Fecha objetivo», el «Avance» y la «Fase».

### Cerrar el proyecto
1. Pulsa «Cambiar estado ▾» y elige la etapa de cierre.
2. En «Cerrar proyecto» escribe, si quieres, el «Resumen de cierre» (por ejemplo «Entregado y aceptado por el cliente») y pulsa «Cerrar proyecto».
3. Cerrado, la pestaña «Proyecto» queda en solo lectura con su resumen.

## Dudas frecuentes
- ¿Qué es «Atrasado»? Un proyecto abierto con la fecha objetivo ya pasada.
- ¿Qué es «en riesgo»? En el Dashboard, un proyecto cuyo avance va más de 20 puntos detrás del tiempo que ya pasó.
- El Dashboard de Proyectos muestra «Abiertos» (y cuántos están en entrega, que van aparte), «Atrasados» (y cuántos en riesgo), «Hitos vencidos», «Horas usadas del presupuesto», «Entregas a tiempo», y los proyectos por salud, por fase, por responsable y por tipo. Las tarjetas con flechita y los números de «Abiertos» y «Atrasados» en las tablas abren su lista.
- ¿Lo ve el cliente? En su Portal del cliente, en «Tus casos y proyectos», ve el avance (%), las fases, los hitos y los casos del proyecto. Ver [[portales_cliente]].
- Los proyectos no piden calificación al cliente al cerrar. Con el módulo Encuestas, el bloque «Opinión» del caso (si tiene contacto) deja «Mandar encuesta» o «Llenar con el cliente» (ver [[encuestas]]).

## Quién puede
- Trabajar proyectos: según tu rol en Servicio (todo, solo lo tuyo, ver sin cambiar o nada).
- Crear tipos de proyecto: solo el Administrador.
