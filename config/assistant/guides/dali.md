---
key: dali
title: El asistente (Dali)
areas: []
keywords: [asistente, dali, como va el negocio, que necesita mi atencion, analisis de conversaciones, de que se quejan, como va el equipo, quien no ha reporto, cobranza, cuanto nos deben, contratos que vencen, ruta de hoy, pedido, no compro, taller, placas, numero economico, actualizar, version nueva, asistente dali, equipo, compañero, dia de otro, el dia de, que tiene hoy, asignar tarea a un compañero, usuario o contacto, ctrl j, preguntale, pedirle, tarjeta, confirmar, propuesta, nombre del asistente, que puedes hacer, que haces, que sabes hacer, para que sirves, alcance, alcance de dali, funciones, capacidades, en que me ayudas, borrador, mensaje programado, delegar seguimiento, ventas, meta, conversacion nueva, openai, via dali, telefono, celular, app, instalar, qr, dictar, voz, microfono, portal, contestar, responder, sin responder, quien me escribio, todas las conversaciones abiertas, conversaciones sin responsable, conversaciones del equipo, que tengo pendiente, mencion, me mencionaron, chat interno, sin asignar, nota interna, plantilla, 24 horas, visitas, ruta, campo, voy en camino, reporte de la visita, nfc, etiqueta nfc, expo, liga, link, ir a la pantalla, mi perfil, abre mi perfil, conversacion nueva, abrir en kontrolya, modelo de openai, modelo para analisis de ventas, preguntas de ejemplo, sugerencias, arma mi cuenta, armar mi cuenta, configurar mi cuenta con dali, llamar, llamale, marcale, llamada de whatsapp]
pages: [profile, business_profile, my_day, field_route, business_summary, collections, contracts, conversation_analysis, route_today]
sources:
  - app/javascript/dashboard/components/assistant/**/*.vue
  - app/javascript/dashboard/views/dali/**/*.vue
  - app/services/assistant/**/*.rb
  - app/controllers/api/v1/accounts/assistant_controller.rb
  - app/javascript/dashboard/routes/dashboard/settings/account/AccountAssistantSettings.vue
  - app/javascript/dashboard/routes/dashboard/settings/profile/DaliOnPhone.vue
  - app/javascript/dashboard/routes/dashboard/settings/businessProfile/BusinessProfile.vue
reviewed: 2026-12-16
---
## Para qué sirve
El asistente (se llama Dali, o el nombre que le puso tu empresa) es el ayudante de quien trabaja en la plataforma: le pides las cosas con tus palabras, escritas o dictadas, y él consulta, registra y te deja listo lo que hay que hacer.
- Contesta sobre tus clientes, casos, agenda, conversaciones y ventas.
- Te propone la acción ya llena (una tarea, una cita, una cotización, la respuesta a un cliente) y tú solo la confirmas: nada se hace sin confirmar.
- Te explica cómo se usa la plataforma.
- Está en todas las pantallas y en una app para el teléfono (ahí, con dictado por voz y avisos).

## Dónde está
- En la caja «Pregúntale a …» de la barra de arriba, en todas las pantallas: escribe y da Enter. Enter con la caja vacía o doble clic en la caja abre el panel.
- Con el teclado: Ctrl + J (Cmd + J en Mac) lo abre o lo cierra; Esc lo cierra.
- El panel se abre a la derecha (arriba dice «Tu asistente · Ctrl + J»; el «+» es «Conversación nueva» y la ✕ lo cierra) y sigue abierto mientras navegas. Entiende lo que estás viendo: si estás en un caso, contacto, organización o conversación, «esto» es ese registro.
- En el teléfono: el portal de Dali, a pantalla completa y con dictado (ver «Usarlo en el teléfono»).

## Qué puede hacer
Su alcance, por área (con un ejemplo de cómo pedirlo):
- Mi día: lo que tienes hoy o esta semana, tareas, citas y lo vencido. «¿Qué tengo hoy?»
- Conversaciones: qué te espera, por partes (sin responder, te mencionaron, chat interno sin leer y, a quien reparte, sin asignar); lee la conversación y te deja la respuesta lista para enviar; fuera de las 24 h de WhatsApp propone la plantilla aprobada ya llena. «¿Qué tengo pendiente?», «dile a Mario que su equipo llega el jueves». También «todas las conversaciones abiertas» (las de toda la empresa que tu rol te deja ver, con su responsable y cuántas tiene cada persona y bandeja) y «¿cuáles no tienen responsable?»; con «Solo lo suyo» en Conversaciones solo salen las tuyas.
- Equipo: contesta en el chat interno y deja notas internas que el cliente no ve. «Contéstale a Ana que ya le mandé el precio.»
- Tu equipo: asignarle una tarea a un compañero y, si tu rol ve la Agenda de todos (Administrador, Supervisor), ver el día de una persona del equipo: sus tareas, citas y atrasadas. «Agrégale una tarea a mi compañero Luis», «¿qué tiene hoy Ana?»
- Clientes: busca contactos, organizaciones y casos (con el mismo buscador de la lupa), cuenta qué ha pasado con un cliente y da de alta contactos nuevos. «¿Qué pasó con Acme?»
  - Toda acción con un cliente (tarea, cita, nota, caso, llamada, seguimiento, cotización) va con un contacto. Lo encuentra por su nombre y apellidos en cualquier orden, solo el apellido, nombre y empresa («Ana de Ferretería Norte»), su correo o su teléfono; si nombras la empresa, usa su contacto principal.
  - Si el nombre les queda a varios («Laura») te los enlista y le contestas «la de Ortiz» o «la primera»; nunca escoge uno por su cuenta. Si no dices con quién y no estás viendo un cliente, te lo pregunta.
  - Solo ofrece dar de alta al contacto si de verdad no existe, con el nombre que tú le diste; si ya hay uno con ese correo o teléfono, usa el que existe.
- Expediente del cliente: busca los archivos de un cliente y se los manda por su conversación con una tarjeta «Mandar archivo». «¿Qué archivos mandó Acme este mes?», «mándale a Mario el contrato» (ver [[expediente_cliente]]).
- Registrar: notas, tareas, tareas agendadas (llamadas, reuniones, visitas) y mensajes programados al cliente. «Agéndame una llamada con Mario mañana a las 10.»
- Tareas: cancelarlas con su motivo, pasarlas a la agenda o sacarlas de ella, reportar su avance sin completarlas y contar su historial. «Reporta avance de la T003: llamé al proveedor, 20 minutos», «¿cómo va la T004?»
- Casos y oportunidades: crear un caso, pasarlo a otra etapa, marcarlo como ganado, perdido o cancelado, posponerlo o retomarlo, y cambiar monto, cierre estimado, probabilidad o el compromiso del cliente. «Marca ganada la oportunidad de Acme.»
- Cotizaciones (si puedes crear en Ventas): armarlas con los productos y precios del Catálogo (la tarjeta trae cantidad, «Precio sin IVA», subtotal, IVA, las retenciones si el cliente es persona moral y total; cada partida toma el impuesto y las retenciones de su producto; al confirmar queda en borrador), mandárselas al cliente y ver las que tiene abiertas. Sigue la regla de precio fijo: sin el derecho «Cambiar precios» de tu rol solo cambia el precio de los productos con «Precio variable». Si la pides en otra moneda («cotízale en dólares…»), los productos con precio en otra moneda entran convertidos con el tipo de cambio del catálogo de Monedas; si falta el tipo de cambio, te dice cuál. Detalle en [[cotizaciones]]. «Cotízale a Mario 3 paneles y la instalación.»
- Ventas (si tienes acceso a Ventas): cómo vas contra la meta, ranking de vendedores y clientes, oportunidades que cierran, vencidas o estancadas, y la salud del embudo. Las cifras son sin IVA; con «Solo lo suyo» son solo tus números. «¿Cómo voy este mes?»
- Seguimiento IA: delegar el seguimiento de un cliente a un agente IA (también con tus plantillas de seguimiento), preguntar cómo va y pausarlo, reanudarlo o cancelarlo. «Dale seguimiento a Mario hasta que confirme la cotización.»
- Tus visitas (si tienes acceso a la Agenda): tus visitas del día, cuál sigue, qué se le hizo la última vez al cliente, avisarle «voy en camino» y dictar el reporte de la visita (ver la guía «Mis visitas»). «Avísale que llego en 20.»
- Tareas con el cliente (si tu empresa usa casos): qué le falta a un cliente, quién tiene tareas vencidas y asignarle una tarea que trabaja en su portal (ver la guía «Tareas con el cliente y su portal»). «Pídele a Acme que firme el contrato.»
- Para quien dirige: cómo va el negocio y lo que necesita tu atención hoy, y el análisis de conversaciones del equipo, de una persona o comparando al equipo, con enfoque Ventas, Atención a clientes o Soporte (si ves Mi negocio; quien no lo ve solo puede pedir el de sus propias conversaciones: «¿cómo voy con mis conversaciones?»); cómo va el equipo y quién no ha reportado hoy (si ves la Agenda de todos); la cobranza (Administrador) y los contratos que vencen o se quedan sin horas (si ves Clientes o Ventas). «¿Qué necesita mi atención hoy?», «¿de qué se quejan los clientes esta semana?», «¿cuánto nos deben?». También cuánto tardamos en contestar (tiempo típico de primera respuesta y de respuesta, lo que contestó la IA aparte) y quién está esperando respuesta ahora o qué se escaló (escalamiento por bandeja); quien no ve Mi negocio, solo lo suyo. «¿Cuánto tardamos en contestar?», «¿quién está esperando respuesta?», «¿qué se escaló hoy?» (ver [[informes]] y [[conversation_analysis]]).
- Venta en ruta (si tu empresa la usa y tienes Ventas): tu ruta de hoy, levantar un pedido y registrar quién no compró, con su tarjeta. «Pedido para Abarrotes López: 10 cajas de agua», «López no compró, tenía producto».
- Taller (si tu empresa lo usa): buscar un equipo por placas, número económico o serie (dueño, su orden abierta y lo que le hicimos) y las órdenes abiertas, esperando refacción o listas para entregar. «¿Qué le hicimos al ABC-123?»
- Captar en la expo (si tienes acceso a Campañas): el enlace NFC de un evento para grabarlo en una etiqueta desde el teléfono y cuántos se captaron. «Quiero grabar la etiqueta NFC de la expo para Ana.»
- Armar o ampliar tu cuenta (solo administradores): eso lo hace Dali · Constructor; el asistente te abre «Construye tu Kontrolya con Dali» ([[crm_builder]]) con tu pedido ya escrito. «Ayúdame a armar mis etapas, vendemos paneles solares.»
- Llamar por WhatsApp: «llámale a Mario», «márcale al cliente de este caso». Te deja la tarjeta «Llamar por WhatsApp» con el cliente, su teléfono y la bandeja; al confirmar, la llamada sale de tu navegador con el mismo cuadro del botón «Llamar» y hablas tú (Dali no habla en la llamada). Si el cliente no ha permitido llamadas, se le manda la solicitud. Solo en bandejas de WhatsApp con llamadas salientes y si eres de esa bandeja o administrador.
- Ayuda de uso: explicar cómo se hace algo, dónde está y para qué sirve. Cada pantalla que menciona sale como liga: haz clic para ir. «¿Cómo creo un contrato?»
- Borradores: redacta un mensaje para que lo copies. En Plantillas de WhatsApp, «Crear con Dali» arma la plantilla completa.

## Cómo se hace
### Pedirle algo
1. Escribe lo que necesitas: «¿qué tengo hoy?», «¿qué pasó con Acme?», «agéndame una llamada con Mario mañana a las 10», «¿cómo creo un contrato?».
2. Al empezar te saluda y te sugiere preguntas de ejemplo según tu rol («¿Qué tengo hoy?»; «¿Qué necesita mi atención hoy?» y «¿De qué se quejan los clientes esta semana?» si ves Mi negocio; «¿Cómo vamos este mes?» y «¿Qué oportunidades cierran esta semana?» si tienes Ventas; «¿Cómo se usa la Agenda?», «¿En qué me puedes ayudar?»); después de cada respuesta puede sugerirte cómo seguir. Haz clic en una para preguntarla.
3. Mientras trabaja dice «Dali está pensando…» (con el nombre de tu asistente).
4. El botón «+» («Conversación nueva») de arriba del panel empieza una conversación nueva.

### Confirmar lo que propone
1. Cuando le pides hacer algo, aparece una tarjeta con los datos ya llenos (título, fecha, responsable, texto…). Su nombre dice qué es: «Nota», «Tarea», «Tarea agendada», «Mensaje programado», «Nuevo contacto», «Crear caso», «Cambiar etapa», «Cerrar oportunidad», «Posponer», «Nueva cotización», «Enviar cotización», «Responder», «Nota interna (el cliente no la ve)», «Cancelar», «Agenda ↔ tarea», «Avance de tarea», «Voy en camino», «Reporte de la visita», «Tarea del cliente», «Enlace NFC», etc. Una tarea agendada avisa «Se agrega a tu Google Calendar» si lo tienes conectado.
2. Revísala y corrige lo que haga falta en la misma tarjeta.
3. Pulsa «Confirmar» para que se haga, o «No» para descartarla. Nada se hace sin confirmar.
4. Al quedar hecha, la tarjeta dice «Hecho» y, cuando aplica, «Ver» abre lo que se creó.
5. Una respuesta a un cliente se manda con «Enviar»: sale por su conversación (WhatsApp, correo, chat…) a tu nombre, como si la escribieras en la pantalla.
6. Un borrador no se confirma: se copia con «Copiar» y tú lo pegas donde lo vayas a mandar.

### Usarlo en el teléfono
1. En tu perfil (Configuración de Perfil), en la sección «Usar Dali en mi teléfono», pulsa «Mostrar código QR».
2. Apunta la cámara del teléfono al código: entras ya firmado al portal de Dali de tu empresa. El código sirve una sola vez y vence en 5 minutos; si vence, pulsa «Generar otro código».
3. Sin QR: en el teléfono abre la dirección de la plataforma terminada en /dali y entra con tu correo y contraseña; te lleva directo a Dali.
4. Instálalo como app para tener su ícono: en Android, menú ⋮ › «Instalar en este teléfono»; en iPhone, desde Safari, Compartir › «Agregar a inicio». Los pasos completos están en la guía «Dali en el teléfono».
5. Para dictar (solo en el teléfono), toca el micrófono, habla y vuelve a tocarlo: el texto queda en el cuadro para que lo revises y lo mandes. Cada nota puede durar hasta 2 minutos.
6. Los botones de abajo empiezan la plática ya encaminada, según tu rol: «Mi día», «Ruta de hoy» (venta en ruta), los de quien dirige («Negocio», «Conversaciones», «Equipo», «Cobranza», «Contratos»), «Sin responder» (si puedes escribir en Conversaciones), «Cotizar» (si puedes crear en Ventas), «Mis visitas» (si tienes Agenda; te contesta en la plática), «Agendar», «Anotar» y «Ventas» (si tienes Ventas).
7. En el teléfono Dali no cambia de pantalla solo: cuando quiere abrir algo deja el botón «Abrir en Kontrolya». Lo que abre (una cotización, un caso) se abre en la plataforma; el botón «Volver a Dali» te regresa. Arriba, «Mis visitas» (si tienes Agenda) abre el portal de campo (llegar, fotos, firma). En el menú ⋮ están «Ir a Kontrolya», «Actualizar» y, si estás en varias empresas, el cambio de empresa. Si sale «Hay una versión nueva», pulsa «Actualizar».

### Contestar una conversación
1. Pregunta «¿qué tengo pendiente?», «¿qué tengo sin responder?» o «¿quién me escribió?» (en el teléfono, el botón «Sin responder»). Dali te contesta por partes, solo las que traigan algo:
   - Sin responder: tus conversaciones abiertas asignadas a ti donde el último mensaje es del cliente y nadie le ha contestado (la que más lleva esperando primero). Una respuesta de un bot no cuenta como contestada.
   - Te mencionaron: donde alguien te mencionó con @ en una nota interna y no has escrito nada desde entonces; dice quién y qué te dijo. Sale de la lista en cuanto escribes algo en esa conversación (respuesta o nota) o se resuelve.
   - Chat interno: las salas con mensajes sin leer, de quién y si alguno te menciona. Al pedirle que te lo lea, queda leído.
   - Sin asignar esperando: solo para quien reparte (administradores y supervisores), cuántas hay por bandeja y desde cuándo la más vieja.
2. Dile qué contestar con tus palabras: «dile a Mario que su equipo llega el jueves». Dali lee la conversación y redacta la respuesta.
3. Revisa el texto en la tarjeta «Responder», corrígelo si hace falta y pulsa «Enviar».
4. Si pasaron más de 24 horas desde el último mensaje del cliente en WhatsApp, solo se puede mandar una plantilla aprobada: Dali te propone la que encaje, ya llena, y la tarjeta la muestra tal como le llegará.
5. Para contestarle a quien te mencionó sin que lo vea el cliente: «contéstale a Ana que ya le mandé el precio». Dali te deja la tarjeta «Nota interna (el cliente no la ve)».
6. En el chat interno: «léeme lo que me escribió Ana» y «dile que sí»: el mensaje sale en esa sala, no a un cliente.

## Límites
- No le escribe al cliente sin tu confirmación: te deja una tarjeta (respuesta, envío de cotización), un borrador o un mensaje programado.
- No hace acciones masivas (a muchos clientes a la vez): para eso están las campañas.
- No le contesta solo a los clientes: eso lo hacen los agentes IA (Agentes listos, Seguimiento IA). Dali es el asistente de quien trabaja en la plataforma.
- Solo ve y propone lo que tu rol te permite, igual que en la pantalla, y lo vuelve a revisar al confirmar:
  - con Clientes en «solo lo suyo», solo tus contactos, organizaciones y contratos;
  - las conversaciones de las bandejas de las que eres miembro;
  - el día de otra persona, solo si tu rol ve la Agenda de todos;
  - sin «ver montos», sin montos de ventas;
  - el Distribuidor cotiza con su lista de precios (lo que no está en su lista va al precio de venta del catálogo, o $0), y no tiene Contratos ni Venta en ruta;
  - el rol Consulta no tiene Mi día, agendar ni anotar;
  - un caso cerrado ya no recibe notas ni tareas.
- Si no sabe algo de cómo se usa la plataforma, te lo dice y anota la pregunta para que la documenten.
- Necesita la integración de OpenAI activa; sin ella el panel avisa «Activa la integración de OpenAI para usar el asistente».
- **Dos Dali, un nombre:** Dali, tu asistente (este panel) te ayuda en el día a día; Dali · Constructor (Inicio › [[crm_builder]]) arma y amplía tu Kontrolya. Si al asistente le pides armar o cambiar algo de la cuenta (un proceso, etapas, módulos, un agente, el portal), te abre el Constructor con tu pedido ya escrito; solo el Administrador.
- **Citas de un tipo:** «agéndale a Mario una limpieza facial»: busca los horarios de ese tipo de cita (quién atiende, duración y reglas) y te deja la tarjeta «Agendar la cita» ([[agenda_citas]]).
- **Encuestas** (módulo Encuestas): «¿cómo nos califican?», «¿qué técnico sale mejor calificado?», «¿de qué se quejan?»: el NPS, la satisfacción, por persona, los temas de los comentarios y la recuperación de las bajas ([[encuestas]]). Quien no ve todo, solo lo que lo califica a él. También cómo está un cliente según sus encuestas: «¿cómo está Ana según sus encuestas?» (el mismo diagnóstico de «Analizar con Dali» en la pestaña Encuestas del contacto).
- **Dali incluido:** una cuenta que se registra trae los primeros días (16, salvo que Kontrolya diga otra cosa) la IA de Kontrolya en todo (Dali, agentes listos, IA de casos, Seguimiento IA, campañas) sin conectar su OpenAI, con un tope de usos al día: si se llega, la IA se pausa hasta el día siguiente. La pestaña Bienvenida de [[academy]] dice cuántos días quedan. Al terminar, o desde antes, el Administrador conecta su cuenta en Ajustes › Integraciones › OpenAI; en cuanto la conecta, se usa siempre la suya. Las cuentas de antes no traen días incluidos. Los Agentes a medida siempre usan la cuenta de OpenAI de la empresa.
- **IA de cortesía (una sola vez por cuenta):** si tu cuenta nunca ha tenido días incluidos, el Administrador puede activar 16 días de IA de Kontrolya en Ajustes › Integraciones › OpenAI con el botón «Activar 16 días de cortesía». También sale si tu OpenAI conectado se quedó sin saldo o la llave ya no sirve: mientras duran los días se usa la de Kontrolya y, en cuanto vuelves a guardar tu llave, se usa la tuya. La cuenta nueva ya usa su cortesía al registrarse. Solo se activa una vez; para otra, habla con Kontrolya. Cuando quedan 7 días o menos, al Administrador le sale un aviso amarillo arriba con «Conectar OpenAI».

## Dudas frecuentes
- ¿Qué puedes hacer? ¿Cuál es tu alcance? Lo de «Qué puede hacer»: consultar, registrar, contestar a tus clientes con tu confirmación, vender (cotizaciones y metas), dar servicio (casos y tareas), trabajo en campo y explicar la plataforma, en la computadora y en el teléfono; siempre dentro de lo que tu rol permite.
- ¿Dali atiende solo a mis clientes? No: te deja la respuesta lista y tú la mandas. Para que un agente atienda solo una bandeja, usa Agentes IA › Agentes listos.
- Le pedí «contéstale» y me preguntó «¿A cuál?»: pasa cuando su mensaje anterior listó varias conversaciones (por ejemplo «¿Qué tengo pendiente?») y no dijiste a quién. Dile el nombre o el número («contéstale a Andrés», «la #3»). La tarjeta «Responder» dice arriba, en grande, a quién va: revísalo antes de «Enviar».
- ¿Cómo sabe si hablo de alguien de mi equipo o de un cliente? Por tus palabras: «usuario», «compañero», «del equipo», «vendedor», «técnico», a quien le asignas la tarea o de quien pides el día es del equipo; «cliente», «contacto», «prospecto» o «la empresa…» es un cliente. Si solo dices el nombre («agrégale una tarea a Ana»), la tarea es para esa persona: si está en tu equipo, queda como responsable (la tarjeta lo muestra antes de confirmar); si no, la busca entre tus clientes.
- ¿«Mi día» de Dali es igual al de la página? Sí: si preguntas por un día (hoy, mañana o ayer), Dali usa la misma lista que Inicio › Mi resumen › Mi día y la tarjeta del Resumen. Muestra solo las citas que siguen agendadas, primero «Mi orden de hoy» y luego por prioridad, y no muestra lo que pasaste a otro día. Te enseña las primeras 10 tareas y te dice cuántas más hay. Si preguntas por varios días (la semana), te da las citas agendadas y las tareas que vencen o que pasaste a un día de ese rango.
- ¿Puedo ver el día de otra persona? Sí, si tu rol ve la Agenda de todos: pregúntale «¿qué tiene hoy Ana?» o, en Inicio › Mi resumen › Mi día, elige a la persona en «Día de:». Con «solo lo suyo» solo ves tu día.
- Cuando me explica algo, ¿cómo llego a la pantalla? Cada pantalla que nombra (por ejemplo «Ventas › Oportunidades») sale como liga: haz clic y te lleva sin perder la plática. En el teléfono se abre en la plataforma y «Volver a Dali» te regresa. Si le dices «ábrela», la abre él.
- «Abre mi perfil» abre tu perfil (tu usuario: nombre, foto, contraseña, avisos y Dali en el teléfono). La configuración de la empresa (nombre, idioma, logo y colores, asistente) está en Ajustes › Tu empresa.
- ¿Dónde queda lo que hizo? En la actividad del caso, marcado como «vía» el asistente.
- ¿Se puede cambiar su nombre? Sí, en Ajustes › Tu empresa, pestaña «Asistente Dali», «Nombre del asistente». Vacío = Dali.
- ¿Recuerda lo que platicamos? Sí, la conversación sigue al volver; con «+» empiezas otra.
- ¿Es la misma plática en el teléfono y en la computadora? Sí: es la misma conversación, con los mismos permisos.
- No me deja dictar: permite el micrófono al navegador (o a la app) cuando lo pida; si lo negaste, actívalo en los permisos del sitio.

## Quién puede
Todos los usuarios lo usan, cada uno con lo que su rol le deja ver y hacer. Solo el Administrador cambia su nombre, en Ajustes › Tu empresa › «Asistente Dali». Ahí mismo, la tabla «Modelos de IA de la plataforma» dice qué modelo de OpenAI usa Dali (y para cifras de ventas) y cada otra parte; es solo informativa: los define Kontrolya para todas las cuentas y se cambian con una actualización.
