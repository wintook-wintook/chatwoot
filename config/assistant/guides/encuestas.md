---
key: encuestas
title: Encuestas y opinión de clientes
areas: [clients, service, sales]
keywords: [encuesta en el chat, contesto la encuesta por whatsapp, agente y encuesta, que es esta encuesta, pestaña encuestas, diagnostico del cliente, analizar encuestas del cliente, como esta el cliente, en riesgo, encuesta, encuestas, nps, satisfaccion, calificacion, calificar, opinion, opinion de clientes, que tan contentos, recomendacion, promotor, detractor, resena, reseña, google, referido, recomendar, qr, liga de encuesta, entrevista, diagnostico, calificacion baja, recuperar cliente, caso de recuperacion, como nos califican, temas, quejas, cansancio, cada cuanto]
pages: [surveys_catalog, survey_results, contacts, case]
sources: [app/javascript/dashboard/routes/dashboard/contacts/components/ContactSurveysTab.vue, app/services/surveys/contact_diagnosis.rb, app/models/survey*.rb, app/services/surveys/*.rb, app/controllers/api/v1/accounts/surveys_controller.rb, app/controllers/api/v1/accounts/survey_responses_controller.rb, app/controllers/public/surveys_controller.rb, app/javascript/dashboard/views/surveys/*.vue, app/javascript/dashboard/components/surveys/*.vue, app/javascript/dashboard/i18n/locale/es/surveys.json]
reviewed: 2026-12-18
---
## Para qué sirve
Saber cómo te califican tus clientes y no perder a los que se van. Mandas encuestas (recomendación NPS, satisfacción, qué tan fácil fue, sí/no, opciones, abiertas o «¿quién te atendió?») solas cuando pasa algo (cierras un caso, entregas en taller, reportas una visita, cierras un evento, va a vencer un contrato, resuelves una conversación), por liga o QR, o las llenas tú con el cliente (entrevista). Todas las respuestas quedan en la ficha del cliente y en Resultados. Es el módulo «Encuestas» (Ajustes › Tu empresa › Módulos).

## Dónde está
- Catálogos › Comunicación › «Encuestas» ([[surveys_catalog]]): tus encuestas, cuándo se mandan y qué pasa después.
- Clientes › «Opinión de clientes» ([[survey_results]]): los resultados.
- En la ficha del cliente: la pestaña «Encuestas» (junto a Notas, desde 2026-12-08). En la de su organización y del caso: el bloque «Opinión».

## Cómo se hace
1. En Catálogos › Encuestas pulsa «Nueva encuesta» y elige una plantilla (Recomendación NPS, Satisfacción del servicio, Entrega en taller, Visita del técnico o vendedor, Después de la compra, Después del evento, Antes de renovar, Entrevista de diagnóstico) o «En blanco».
2. Pestaña «Preguntas»: agrega, quita y ordena; cada una con su tipo, si es obligatoria y desde cuánto cuenta como baja. «Solo si la anterior salió baja» sirve para preguntar «¿qué falló?» solo a quien calificó bajo. Desde el 18 de diciembre de 2026: hasta 25 preguntas por encuesta (antes 10), y «Mostrar esta pregunta: solo si en «…» contestó «…»» para que una pregunta salga según la respuesta de una de sí/no o de opciones (por ejemplo, «¿Cuáles son tus dudas?» solo si contestó «No» a «¿La demo te ayudó?»).
3. Pestaña «Cuándo se manda»: elige el momento (al resolver o cerrar un caso, cuando un caso llega a una etapa, al reportar una visita agendada, al cerrar un evento, días antes de que venza un contrato, al resolver una conversación, cuando una cita de un tipo se marca como hecha), sus condiciones (tipo de caso, etapa, bandeja, días antes) y cuánto esperar. Sale sola por WhatsApp (si la conversación tiene abiertas sus 24 h) o por correo; si no se puede, queda «Por contestar» en la ficha del cliente para copiar su liga y mandarla a mano.
4. Pestaña «Qué pasa después»: con calificación baja se abre un **caso de recuperación** (eliges el tipo de caso, para quién —quien lo atendió, el responsable del cliente o una persona fija— y el plazo en horas). Con un promotor (9–10 o 5 de 5) se le pide una **reseña** (pega la liga de Google) y que te **recomiende** con alguien (le llega una liga; quien recomienda entra como prospecto con el responsable de quien lo recomendó).
5. Pestaña «Liga y QR»: la liga general y su QR para el mostrador, una expo o el ticket impreso; pide nombre y teléfono o correo y la respuesta cae en ese cliente (si no existe, se da de alta).
6. Guarda.

### Mandar o llenar una encuesta a mano
En la ficha del cliente, pestaña «Encuestas» (en la organización o el caso, bloque «Opinión»): «Mandar encuesta» (ahora por WhatsApp o correo, o solo copiar la liga) o «Llenar con el cliente» (la contestas tú mientras platicas con él; queda como «Entrevista» y con tu nombre).

### Para no cansar a los clientes
Abajo de Catálogos › Encuestas (solo el Administrador lo cambia): máximo de encuestas por cliente en un periodo (de fábrica 2 en 30 días) y no mandar a quien tiene un caso abierto. Además, cada encuesta puede decir «no mandarla al mismo cliente antes de N días» (el NPS, cada 90) y un mismo caso o visita nunca la manda dos veces.

## Resultados
### La pestaña Encuestas del cliente
1. Abre el contacto y la pestaña «Encuestas» (sale solo con el módulo Encuestas prendido; ya no va en la columna de la izquierda).
2. Arriba: cuántas ha contestado y su promedio, con «Mandar encuesta», «Llenar con el cliente» y «Analizar con Dali».
3. Abajo, todas las que contestó (la más nueva primero), con su fecha, canal y calificación. Al pulsar una se abre con cada pregunta y lo que contestó, en el orden de la encuesta; también las que se le mandaron y no contesta (con «Copiar liga»).
4. «Analizar con Dali» hace su diagnóstico con todo lo que ha contestado: cómo está con ustedes (Contento, Neutral, En riesgo o Molesto), lo que le gusta, lo que le molesta, cómo ha cambiado, qué hacer (hasta 3 acciones) y 1 o 2 frases suyas. Se guarda en el contacto: al volver a la pestaña sale el último sin gastar IA, con su fecha; si contestó otra después, avisa «Hay N respuesta(s) nueva(s): analiza de nuevo». Necesita la IA (OpenAI o Dali incluido).
5. Dali también lo hace: «¿cómo está Ana según sus encuestas?», «analiza las encuestas de este cliente».

Clientes › Opinión de clientes: NPS (de -100 a 100: promotores menos detractores), satisfacción (1 a 5), facilidad (1 a 7), cuántos contestan y cuántas bajas; cómo va en 6 meses; por persona del equipo y por encuesta; «De qué hablan» (los temas de los comentarios, sacados con IA, con cuántos negativos); la recuperación (bajas, con caso, casos cerrados y clientes que después calificaron mejor) y los últimos comentarios. Quien no ve todo Clientes o Servicio solo ve las respuestas que lo califican a él. Dali también lo contesta: «¿cómo nos califican?», «¿qué técnico sale mejor calificado?», «¿de qué se quejan?».

## Lo que conecta
- La calificación de siempre al cerrar un caso (del portal del servicio) y las respuestas de las campañas de encuesta también salen en los resultados. Si una encuesta del módulo ya se manda al cerrar ese tipo de caso, la calificación de siempre ya no sale (no le llegan dos).
- En una campaña de encuesta puedes tomar las preguntas de una encuesta del catálogo ([[campaigns]]).
- Los agentes de IA saben cómo calificó el cliente la última vez: si calificó bajo lo tratan con cuidado.
- Cada encuesta que se le manda al cliente (al cerrar su caso, después de su visita o cita, por un evento, por la renovación de su contrato…) se integra sola al agente de IA que atiende esa conversación (los agentes listos), como si lo supiera desde el inicio. Sabe qué encuesta es, por qué y cuándo se le mandó, su liga y sus preguntas. Si el cliente pregunta qué es, le explica y le da su liga. Si da su calificación o su comentario en el chat, el agente lo guarda en esa encuesta (cuenta igual en resultados, informes y en lo que pasa después, como el caso de recuperación). Si trae una queja o pide algo, atiende eso primero y no le insiste con la encuesta; por su cuenta la menciona a lo más una vez. Si tiene varias encuestas en distintos momentos, sabe de todas. No hay que configurar nada.
- Si la conversación no la atiende ningún agente, la persona asignada ve una nota «El cliente escribe después de la encuesta…» con su liga (una vez por encuesta).
- El Constructor puede armar encuestas por giro ([[crm_builder]]).
