---
key: agentes_vendedor_campana
title: Agente «Vendedor de campaña»
areas: [ai_agents]
category: Agentes IA
keywords: [objeciones, objeciones de la oferta, relevo de la campana, vendedor de campana, campanas, campana con vendedor ia, toca la puerta, relevo, le interesa, invitar, invitacion a evento, confirmar asistencia, ofrecer, promocion, reactivar, renovar, encuesta de satisfaccion, oferta de ejemplo, probar]
pages: [ready_agents, ai_agents]
sources: [app/javascript/dashboard/views/readyAgents/CampaignSellerModal.vue, app/services/motor2/functions/campaign_seller.rb, app/javascript/dashboard/views/campaigns2/CampaignFiles.vue]
reviewed: 2026-12-09
---
## Para qué sirve
El agente que atiende las respuestas de tus Campañas con Vendedor IA: despierta el interés con la oferta de la campaña, resuelve las primeras dudas y pasa al interesado a quien sigue. El proceso completo de una campaña por correo está en [[campana_correo_vendedor_ia]].

## Dónde está
Agentes IA › Agentes listos: «Editar» en el agente (o crea uno nuevo). Lo común a los tres agentes (crear, imágenes y archivos, Cómo habla tu empresa, pausar, probar) está en [[agentes_listos]]. El «Tono» del agente viene «Igual que la empresa»; cámbialo solo si este agente debe hablar distinto.

## Cómo se hace
### Vendedor de campaña
- Cada Campaña con Vendedor IA arma su propio vendedor (ver [[campanas_eventos]]), pero una campaña NUEVA empieza con lo que tengas aquí (menos el nombre, el tono y las indicaciones: empieza igual que tu empresa): su firma y fuentes, en cuántas horas le escribe alguien al interesado, el seguimiento corto, cotizar, cuánto espera antes de contestar, y los toques y su intervalo (si el intervalo está en minutos, en la campaña se sube a horas). Si no tienes este agente, toma lo de la última campaña. Lo que cambies aquí no cambia las campañas que ya creaste: esas se cambian en la campaña.
- Sus «Imágenes y archivos» se copian a cada campaña nueva con su descripción y cuándo se mandan (los de «En el toque N» van sin el toque: en la campaña los archivos no van por toque). En una campaña ya creada se cambian en la campaña (paso de la oferta › «Imágenes y archivos de esta campaña»). «Duplicar» una campaña copia los de esa campaña, no los de aquí.
- Pasos del asistente (pestañas arriba): El agente · Tu empresa · Qué sabe · Cómo platica y el relevo (con tus Indicaciones abajo) · Seguimiento · Cotizaciones · Imágenes y archivos. Ya no lleva «Qué ofreces» ni «Canal y toques»: eso va en cada campaña.
- El vendedor solo se configura: ya no trae oferta de ejemplo ni chat de prueba. Se prueba en la campaña, con su oferta de verdad: en «Pruébalo y lanza», «Simular la campaña», «Chatear con el vendedor» o «Prueba real» (ver [[campanas_eventos]]).
- En «El agente» va la firma de sus correos. En «Cómo platica» eliges con quién agenda citas (los calendarios), que usan las campañas con meta «Agendar cita». Las plantillas de WhatsApp para el seguimiento pasadas las 24 h y el aviso de cita salen de todas tus bandejas de WhatsApp; la revisión de cada campaña avisa si una no está aprobada en la bandeja de esa campaña. «Archivos generales»: los que sirven para cualquier campaña (catálogo, presentación de la empresa, lista de precios); se pueden ligar a cualquiera de los 6 toques. Las imágenes de una oferta van en la campaña (pestaña «Imágenes y archivos»); si la campaña y el vendedor tienen un archivo con el mismo nombre, gana el de la campaña. «Desde el primer envío» hace que un archivo general vaya con el primer toque (en correo, adjunto al primer correo; en WhatsApp solo si ese toque no sale como plantilla). Para quitar uno, el botón «Quitar» de su renglón (pide confirmar y avisa si no se pudo). En la campaña, los toques y su intervalo de este vendedor vienen de inicio en «Si no contesta» (se pueden cambiar ahí).
- Lo que hace según el tipo de campaña:
  - Vender productos (también a «Clientes que ya no compran», antes Reactivar): despierta el interés con los productos y el precio de promoción de la campaña (si pide precio, cotiza con la promoción mientras esté vigente; en Reactivar sabe qué compró el contacto la última vez); si le interesa, lo pasa a quien sigue (o le agenda una cita, si la campaña lo pide y hay alguien con Google Calendar).
  - Generar citas: presenta lo que hace la empresa y su gancho (si hay) para que agende; no cotiza ni recomienda productos del Catálogo; si preguntan un precio, lo dice solo si está en la ficha o en sus fuentes y regresa a la cita.
  - Recordar/renovar: le recuerda lo que le vence de SU contrato (qué, cuándo y cuánto) y cómo pagar; si dice que ya pagó, queda una tarea al responsable del contrato para verificarlo.
  - Invitar: con el evento de la campaña (fecha, lugar y liga salen de Eventos). Cuando dice que va (o que no), queda confirmado o cancelado en la lista del evento.
  - Encuesta: hasta 5 preguntas (del 0 al 10, del 1 al 5, sí o no, o abierta); las hace tal cual, en orden y una por mensaje. Si una calificación queda por debajo de la de esa pregunta (7 por omisión en las de 0 a 10), levanta el caso que se puso en «Si califica bajo» (a quién, tipo y prioridad) y contesta el texto de ese paso.
- El relevo: si le interesa, lo pasa al agente de la bandeja («Atención a prospectos», o «Atención a clientes» si ya es cliente) en la misma conversación y sin que lo note: el de campaña no contesta y el que sigue contesta ese mismo mensaje, con una nota de contexto («le interesó la campaña X…»). Si no hay agente, o eliges «a una persona», va a la persona o equipo que elijas (si la campaña tiene tablero de entrega, entra ahí con su plazo). Esto es el valor por omisión: en la campaña, «Cuando le interesa» manda al interesado al agente de la bandeja o a una persona o equipo, y «Cómo platica» dice a quién pasa el que pide una persona.
- Objeciones: en el vendedor van las generales (sirven para todas las campañas: «ya tengo proveedor», «¿quiénes son?»); las de una oferta («está caro» en esa promo) van en la campaña. Si se repite la misma objeción, gana la de la campaña.
- Siempre: una pregunta por mensaje; de la oferta solo dice lo que pusiste o lo que está en tus fuentes; si dice que no, se despide sin insistir y no hay más toques; «ya no me escriban» lo da de baja.
- «Ahora no»: si dice que ahorita no, que le escriban en otra fecha o llega una respuesta de fuera de la oficina, no lo cierra: se le vuelve a escribir una sola vez en esa fecha (30 días si no dice), en horario hábil.
