---
key: calificaciones
title: Calificar al cerrar (calificaciones de los clientes)
areas: [reports, service]
keywords: [calificaciones, calificacion, calificar, encuesta, encuesta de satisfaccion, satisfaccion, csat, estrellas, comentario del cliente, como nos califican, promedio de calificacion, calificacion por tecnico, calificacion por cliente, pedir calificacion, calificar al cerrar, al cerrar el caso, liga para calificar, no le llego la encuesta, dos encuestas]
pages: [case_ratings, business_profile, case_types]
sources: [app/services/case_survey.rb, app/services/case_ratings/report.rb, app/controllers/api/v1/accounts/case_ratings_controller.rb, app/javascript/dashboard/views/caseRatings/CaseRatings.vue, app/javascript/dashboard/views/gestorTickets/typeDetail/SurveyTab.vue, app/views/public/service_portals/show.html.erb]
reviewed: 2026-12-09
---
## Para qué sirve
- Al resolver o cerrar un caso de Soporte o una Orden de trabajo, Kontrolya le manda al cliente un mensaje con su liga para calificar el servicio de 1 a 5 estrellas y dejar un comentario.
- En Informes › Calificaciones ([[case_ratings]]) ves el promedio del mes por técnico, por tipo de caso y por cliente, cuántas se pidieron y los comentarios.
- «Calificar al cerrar» viene para todas las cuentas.

## Cómo se hace
### Que se pida sola
1. Ya viene prendido para todas las cuentas.
2. Al resolver o cerrar el caso, el mensaje sale por la conversación del caso (o la más reciente del cliente). Si el caso es de una organización sin contacto, se le manda a su contacto principal (o, si no tiene, al que platicó más reciente). En el taller se pide al entregar el equipo (caso cerrado).
3. El cliente abre su liga, elige las estrellas, escribe si quiere un comentario y pulsa enviar. La calificación queda en el caso.

### Que un tipo de caso no la pida
1. Entra a Catálogos › Casos y servicio › Tipos de caso ([[case_types]]) y abre el tipo.
2. En Soporte, pestaña «Al cerrar»; en Órdenes de trabajo, pestaña «Trabajo en campo».
3. Quita la palomita «Pedir calificación al cliente al cerrar».

### Ver las calificaciones
1. Informes › Calificaciones ([[case_ratings]]).
2. Elige el mes arriba a la derecha.
3. Arriba: promedio, cuántas calificaron, cuántas se pidieron (y qué % contestó) y cuántas fueron de 1 o 2 estrellas. Abajo, por técnico, por tipo y por cliente, y los comentarios con la liga a cada caso.

## Reglas y límites
- Se pide una sola vez por caso y nunca si el cliente ya calificó.
- Una sola encuesta: si se pidió la del caso en una conversación, la encuesta de la conversación (CSAT de la bandeja) no sale en las siguientes 24 horas.
- En WhatsApp el mensaje solo sale con la ventana de 24 horas abierta. Si no se pudo mandar, queda una nota en el caso con la liga para que se la mandes cuando te escriba.
- Las oportunidades y los proyectos no piden calificación. Tampoco los casos de tu propia empresa («Uso interno»): no se pide ni cuentan en Informes › Calificaciones.
- La ven el Administrador y quien ve Informes o todo Servicio.

## Preguntas frecuentes
- ¿Por qué al cliente no le llegó? Revisa la nota del caso: la ventana de WhatsApp estaba cerrada o no tenía conversación.
- ¿Dónde veo la calificación de un caso? En el caso (reporte de servicio) y en Informes › Calificaciones.

## Con el módulo Encuestas
- Si prendes el módulo «Encuestas» ([[encuestas]]), puedes mandar una encuesta más completa al cerrar un caso (varias preguntas, caso de recuperación por calificación baja, reseña y referido). Si una encuesta del módulo ya se manda al cerrar ese tipo de caso, esta calificación ya no sale: al cliente no le llegan dos.
- Las calificaciones de aquí también salen en Clientes › Opinión de clientes ([[survey_results]]), junto con las de las encuestas.
