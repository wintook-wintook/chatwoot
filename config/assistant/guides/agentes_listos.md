---
key: agentes_listos
title: Agentes listos
areas: [ai_agents]
keywords: [agentes listos, imagenes y archivos, cuando se hable de, archivo por tema, mandar imagen, mandar foto, flyer, folleto, catalogo pdf, subir archivos, descripcion del archivo, cuando muestre interes, al confirmar el evento, al levantar un caso, vendedor de campaña, campañas, invitar, invitacion a evento, confirmar asistencia, ofrecer, promocion, reactivar, renovar, encuesta de satisfaccion, relevo, le interesa, toques, plantilla por toque, atencion a clientes, clientes, soporte, comercial, administrativo, areas, ejemplos si y no, probar la matriz, levantar caso, folio, severidad, cotizacion, demo, visita, factura, rfc, canalizar, no es cliente, varias cosas a la vez, productos y precios, catalogo de productos, no doy precios, hablar con una persona, pasar a un asesor, retomar preguntas, mensaje de bienvenida, bienvenida, orden de las preguntas, asistente, wizard, crear uno, varios agentes, lista de agentes, nombre que ve el cliente, motor 2.0, como habla tu empresa, tono general, tono del agente, igual que la empresa, de tu o de usted, detalle del estilo, firma, quien es quien, distribuidores, nota para ia, tu negocio, preguntas para calificar, temperatura, caliente, tibio, frio, objeciones, esta caro, datos obligatorios, agente listo, atencion a prospectos, prospectos, anuncios, redes sociales, campañas de redes, activar agente, chat de prueba, sofi, calificar, descartar, pasar a una persona, atendida por, pausar agente, reanudar agente, agendar cita, cita, horarios, horario ocupado, no disponible, reconectar google, mover cita, cancelar cita, agentes a medida, ya es cliente, esperar antes de contestar, mensajes seguidos, cuantos segundos espera, como le va, metricas del agente, cobranza, seguimiento, bandeja compartida, prospectos y clientes en la misma bandeja, no escribirle, proximo recordatorio, empresa del contacto, organizacion]
pages: [ready_agents, ai_agents, company_voice, agent_tester, follow_up_presets]
sources:
  - app/javascript/dashboard/views/readyAgents/*.vue
  - app/javascript/dashboard/i18n/locale/es/assistant.json
  - app/models/tracking_template.rb
  - app/services/motor2/inbox_router.rb
  - app/services/motor2/functions/*.rb
reviewed: 2026-12-09
---
## Para qué sirve
Los agentes listos vienen armados por nosotros. Cada función (por ejemplo «Atención a prospectos») trae su asistente: contestas sus preguntas paso a paso, le pones nombre, eliges en qué bandejas atiende y listo. Desde ese momento contesta solo en esas bandejas, sin automatizaciones.
Puedes tener varios del mismo tipo (por ejemplo «Ana – Facebook» y «Recepción web»). Todos quedan en la lista de agentes con la etiqueta de su función, así que también se pueden usar en campañas, automatizaciones, asignación masiva, «Delegar seguimiento» y Dali. Usan el motor nuevo de agentes (2.0), el mismo de los agentes a medida 2.0.

## Dónde está
En el menú «Agentes IA» › «Agentes listos» (la primera opción, [[ready_agents]]): una tarjeta por función, con los agentes que ya creaste, si está «Prendido» o «Apagado», cuántas pláticas está «atendiendo» y «Crear uno». «Cómo le va» abre sus números de los últimos días (por ejemplo, cuántos calificó o agendaron cita). También salen en «Agentes a medida» (la lista de agentes), con la etiqueta de su función; al abrir uno desde ahí se abre su mismo asistente.

## Qué agentes hay
- **Seguimiento** (el Seguimiento IA): le da seguimiento a un cliente hasta lograr un objetivo. No se activa por bandeja: se delega en cada conversación o caso con «Delegar seguimiento» (o pidiéndoselo a Dali) y eliges uno de sus tipos, que son las plantillas de seguimiento («Plantillas de seguimiento» en su tarjeta). Si la conversación la atiende otro agente listo, ese se hace a un lado mientras dura el seguimiento y la retoma al terminar. Ver [[seguimiento_ia]].
- Atención a prospectos: atiende a la gente nueva que escribe (anuncios en redes, página, campañas), contesta sus dudas con tus fuentes (respuestas predefinidas, catálogo, hojas…), lo califica con tus preguntas y lo pasa a tu equipo o le crea la oportunidad.
- Atención a clientes: atiende a tus clientes. Entiende si lo que pide es de Soporte, Comercial o Administrativo (o de otra área que agregues), contesta con tus fuentes, levanta su caso o registra la oportunidad, o lo pasa al equipo de esa área.
- Vendedor de campaña: ya no sale en Agentes listos (en su lugar está la tarjeta «Seguimiento»); se arma y se cambia dentro de cada campaña, en Campañas › De agentes IA ([[campaigns]]). Toca la puerta en tus campañas. La campaña manda el primer mensaje y él sigue cuando el contacto contesta: invita a un evento, ofrece, reactiva, recuerda una renovación o hace una encuesta; resuelve las primeras dudas y pasa al interesado a quien sigue.
- Cobranza: le cobra a tus clientes con saldo, con tu cartera de Ventas › Cobranza ([[collections]]; Excel hoy; tu sistema administrativo después): les da el resumen de saldo y los datos para pagar, registra promesas de pago y comprobantes, y pasa al cobrador lo que necesita una persona. Ver [[cobranza]].

## Cómo se hace
Cada agente tiene su guía con todo lo que hace: [[agentes_atencion_prospectos]] (preguntas, citas, cotizar, seguimiento), [[agentes_atencion_clientes]] (áreas, soporte, casos) y [[agentes_vendedor_campana]] (campañas). Aquí va lo común a los tres.
### Crear un agente
1. Entra a Agentes IA › Agentes listos y en la tarjeta de la función pulsa «Crear uno». Se abre su asistente, paso a paso.
2. Paso «El agente»: el «Nombre del agente (para tu equipo)» (por ejemplo «Ana – Facebook»), el nombre que ve el cliente (opcional, por ejemplo «Ana»), el «Tono» (por omisión «Igual que la empresa», el tono de «Cómo habla tu empresa»; Cercano, Formal o Directo solo si este agente debe hablar distinto), las «Bandejas donde atiende» y «Esperar antes de contestar» (3, 5, 8, 15 o 30 segundos: si el cliente manda varios mensajes seguidos, contesta todo junto; en WhatsApp conviene 15 s, en el chat de la página bastan 5 s). Una bandeja solo puede tenerla un agente prendido, salvo el par «Atención a prospectos» + «Atención a clientes»: pueden compartir bandeja y quien ya es cliente va con el de clientes y los demás con el de prospectos. Sin nombre y bandeja no deja avanzar.
3. Los pasos van como pestañas arriba (puedes saltar a cualquiera al editar). En Atención a prospectos, al crear abre en modo rápido (El agente · Qué le preguntas · Al calificar) y «Ver todos los ajustes» abre los 9: El agente · Tu empresa · Qué le preguntas · Qué sabe · Cómo platica (con tus Indicaciones abajo) · Al calificar · Seguimiento · Imágenes y archivos · Precios y cotización. Atención a clientes cambia «Qué le preguntas» y «Al calificar» por «Qué atiende»; el Vendedor de campaña no tiene esos dos pasos; Cobranza tiene los suyos (ver [[cobranza]]). En Atención a prospectos, si pide su cotización antes de terminar tus preguntas, por omisión primero le hace las que faltan (se cambia en «Precios y cotización»; ver [[agentes_atencion_prospectos]]). «Guardar» está siempre abajo.
4. Prueba en el «Chat de prueba» de la derecha (está en todos los pasos): tú eres el cliente. Ves qué contesta y qué hizo (buscó en lo que sabe, guardó un dato, calificado…). No se guarda ni se manda nada.
5. Pulsa «Guardar». Si quedó «Prendido», empieza a atender en esas bandejas. Los cambios que guardes los toma desde el siguiente mensaje.
6. Para cambiarlo, el lápiz de su renglón (o ábrelo desde la lista de agentes): se abre el mismo asistente y puedes saltar a cualquier paso y guardar.

### Ver cómo se ve una plantilla de WhatsApp
Junto a cada plantilla que eliges (seguimiento corto, aviso de cita, cotización, después de pasarlo, los avisos de Cobranza y, en las campañas, Recordatorio de cita, Último aviso y Recordatorios del evento) está el botón «Ver»: muestra cómo le llega en el teléfono. Si la plantilla ya no está en tus bandejas de WhatsApp (se borró o no se ha sincronizado), «Ver» lo dice.

### Imágenes y archivos (los tres agentes listos)
- En el paso «Imágenes y archivos» subes lo que el agente puede mandar: fotos del producto, flyer, catálogo o temario en PDF, mapa, instructivo…
- A cada uno ponle una descripción («foto del paquete Básico con su precio», «mapa para llegar al evento»). El agente no ve lo que hay dentro de la imagen: con la descripción sabe cuándo sirve y no inventa lo que trae.
- Cuándo se manda (puedes marcar varias):
  - Todos: «Cuando lo pida o le sirva».
  - Vendedor de campaña: «Cuando muestre interés (una vez)» (sale una sola vez, en la primera muestra de interés: cuando se le manda la información, le interesa y pasa el relevo, pide cotización, pide la liga o dice que ya lo hizo; en correo va adjunta al primer correo), «Al confirmar el evento» (solo en Invitar; también si confirma con la palabra clave) y «Cuando lo pida o le sirva». En Invitar, «Cuando muestre interés» sale con la información del evento. La apertura y los toques no llevan archivos: en WhatsApp salen como plantilla; si quieres una imagen ahí, ponla en el encabezado de la plantilla. «Revisar y lanzar» avisa de la imagen que nunca se mandaría.
  - Atención a prospectos: «Con la bienvenida» y «Al agendar la cita». Además, «Cuando se hable de…»: escribe palabras separadas por coma (financiamiento, crédito, enganche) y, si el cliente dice una, se manda sola una vez en la plática (por ejemplo, la imagen de la caja o banco con el que financias).
  - Atención a clientes: «Al levantar un caso» (va con el folio).
- La imagen del primer mensaje de una campaña no va aquí: va como encabezado de la plantilla de WhatsApp (Catálogos › Plantillas de WhatsApp, [[whatsapp_templates]]).
- Manda máximo 2 por mensaje y no repite uno, salvo que se lo pidan otra vez. Nunca dice «te mando la foto» si no la manda: el sistema lo revisa.
- WhatsApp acepta imagen JPG o PNG hasta 5 MB, video hasta 16 MB y PDF hasta 100 MB; si el archivo no cumple, no se sube y te dice por qué. En un toque, el archivo solo sale si la ventana de 24 horas está abierta.
- En un agente nuevo, los archivos se suben al guardarlo. En el chat de prueba ves «📎 Mandó: …» cuando manda uno.
- «Reemplazar archivo» (en su renglón) sube otro archivo en su lugar: se quedan su nombre, su descripción y cuándo se manda.
- En el Vendedor de campaña, estos archivos se copian a cada campaña nueva; en una campaña ya creada se cambian en la campaña (ver [[agentes_vendedor_campana]]).

### Cómo habla tu empresa (lo general de todos los agentes)
En Agentes IA › «Cómo habla tu empresa» ([[company_voice]]; también en Ajustes › Tu empresa, pestaña «Cómo habla tu empresa»; solo el Administrador) llenas lo que aplica a todos: quiénes somos, el «Tono» (un combo: Cercano y amable de tú, Formal y respetuoso de usted, o Directo y práctico de tú), el «Detalle del estilo» (lo fino, p. ej. «sin emojis, frases cortas»), cómo firmar, quién es quién (por ejemplo «los distribuidores son socios: se les pregunta por sus prospectos»), qué decir fuera de horario, lo que nunca deben hacer y palabras propias. Abajo, en «Datos del negocio», van los datos fijos de la empresa para todos los agentes: qué vendes, a quién, dónde das servicio, por qué elegirlos, precios/pagos/tiempos y otros datos (horario, dirección, teléfono…). Lo que pongas en «Tu negocio» de un agente manda sobre esto. Lo toman el Seguimiento IA y todos los Agentes listos; lo particular de cada uno manda. El tono es uno solo: el de la empresa, salvo que en el agente elijas otro en su «Tono»; ese es el único que le llega a la IA, así no se contradicen. «Probar» arma un mensaje de ejemplo sin guardar ni enviar. Los Agentes a medida no lo usan: tienen su propio entrenamiento.

### Pausar o reanudar en una conversación
En el panel de la conversación sale el nombre del agente y «atendiendo», con «Pausar». Pausado ya no contesta en esa conversación; «Reanudar» lo regresa. «Pausar» sirve también cuando todavía no le escribe (pendiente o programado); si el agente ya terminó con esa plática, te avisa que no hay nada que pausar. También se pausa desde el campo «Agente IA» › «Sin agente» (ver [[conversaciones]]). Si tiene programado un recordatorio o una plantilla, sale «Próximo recordatorio» o «Próxima plantilla» con «No escribirle» para cancelarlo. Si una persona del equipo le escribe al cliente, el agente se hace a un lado solo en esa conversación. En la lista de conversaciones, Conversaciones › Agentes de IA muestra lo que están atendiendo (ver [[conversaciones]]).

### Apagar o cambiar un agente
En su tarjeta: «Apagar» o «Prender» (no cambia su configuración), el lápiz para cambiar lo que contestaste y el bote para borrarlo. Si ya atendió pláticas o lo usa una campaña, en vez de borrarse se archiva: deja de atender y sale de las listas.

### Probarlo con el Probador de agentes
Como está en la lista de agentes, se prende «En prueba» en su renglón y se prueba en Inicio › Probar agentes ([[agent_tester]]) con 👍/👎, lotes y revisión, como cualquier agente 2.0. Lo que el entrenador corrige queda en «Indicaciones», al final del paso «Cómo platica» de su asistente.

## Reglas y límites
- Por su bandeja solo contesta cuando el cliente escribe; no le escribe primero (una campaña sí puede usarlo para escribir primero).
- Si la conversación ya tiene otro agente (por una campaña o una automatización), contesta ese.
- Para agendar con horarios en el chat necesita al menos una persona con Google Calendar conectado (con un tipo de cita, quien atiende sale del tipo y su horario).
- Citas con un tipo de cita (Atención a prospectos y Atención a clientes): eliges «Agenda con un tipo de cita» (Catálogos › Ventas › Tipos de cita, [[appointment_types]]) y «Cómo le ofrece la cita»: «Le da horarios en el chat», «Le manda la liga de reservas» o «Ambas» (la liga solo con el tipo público y guardado). Con tipo ya no salen en el agente con quién agenda, los minutos, el lugar ni «Citas de servicio»: salen del tipo. Con Agenda avanzada, la confirmación y el «si falta, otra fecha» los manda el tipo y no el agente. Ver [[agenda_citas]].
- No inventa precios ni promociones: usa las respuestas predefinidas y el catálogo; si no lo encuentra, lo pasa al equipo.
- Lee la nota «para IA» del contacto (si tiene) para personalizar, sin recitársela.
- La empresa del cliente es la organización ligada al contacto (el campo «Empresa» del contacto ya no se usa). Si el cliente dice su empresa, Atención a prospectos y el Vendedor de campaña la ligan a su organización y, si no existe, la crean como prospecto y dejan nota; Atención a clientes solo deja la nota.
- Necesita la integración de OpenAI de la cuenta.
- Si en la conversación corre un Seguimiento IA, contesta ese; el agente listo espera.
