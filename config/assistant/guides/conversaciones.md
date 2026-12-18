---
key: conversaciones
title: Conversaciones
areas: [conversations]
keywords: [en campaña, pestaña en campaña, conversaciones de campaña, se juntan las campañas, campañas en el chat, conversacion, conversaciones, chat, chat con clientes, chat con el cliente, whatsapp, correo, bandeja, responder, mensaje, nota privada, asignar, asignar a mi, resolver, reabrir, abrir, pendiente, posponer, etiqueta, filtro, filtrar conversaciones, guardar filtro, carpeta, editar carpeta, ventana 24 horas, plantilla, menciones, mencionar, mencionar a un companero, arroba, avisar a un companero, no atendidas, sin responder, ligar caso, programar mensaje, mias, no asignadas, todas, ordenar, prioridad, urgente, marcar como no leido, seleccionar varias, cambiar estado, bloquear contacto, desbloquear, enviar transcripcion, buscar mensajes, cambiar el diseno, participantes, unirse a la conversacion, macros, firma, grabar audio, adjuntar, adjuntar archivo, archivo muy grande, archivo no guardado, archivo vencido, no me deja adjuntar, emoji, llamar, llamada, llamada de whatsapp, llamar por whatsapp, marcarle, permitir llamadas, contestar llamada, colgar, silenciar, agentes de ia, agente ia, solo agente ia, atendidos por personas, la atiende la ia, convertirlo en prospecto, organizacion del contacto, empresa del contacto, mover a otro caso, hacer principal, desligar del caso, quitar del caso, sin agente, pausar agente, pasar a seguimiento ia, cambiar agente ia]
pages: [conversations, mentions, unattended, inbox_view, conversation, case, contact, labels, organizations]
sources:
  - app/javascript/dashboard/routes/dashboard/conversation/Conversation*.vue
  - app/javascript/dashboard/components/ChatList.vue
  - app/javascript/dashboard/components/ChatListHeader.vue
  - app/javascript/dashboard/components/widgets/conversation/**/*.vue
  - app/javascript/dashboard/components/widgets/WootWriter/ReplyTopPanel.vue
  - app/javascript/dashboard/components/widgets/WootWriter/ReplyBottomPanel.vue
  - app/javascript/dashboard/components/buttons/ResolveAction.vue
  - app/javascript/dashboard/routes/dashboard/conversation/*.vue
  - app/javascript/dashboard/routes/dashboard/conversation/contact/ContactInfo.vue
  - app/javascript/dashboard/routes/dashboard/conversation/conversation.routes.js
  - app/javascript/dashboard/components/layout/config/sidebarItems/conversations.js
  - app/javascript/dashboard/i18n/locale/es/chatlist.json
  - app/javascript/dashboard/i18n/locale/es/conversation.json
  - app/finders/conversation_finder.rb
  - app/javascript/dashboard/components/widgets/calls/*.vue
  - app/javascript/dashboard/i18n/locale/es/whatsappCalls.json
reviewed: 2026-12-18
---
## Para qué sirve
Aquí llegan y se contestan los mensajes de los clientes de todos los canales (WhatsApp, correo, chat de la página web y otros).

## Dónde está
Conversaciones, en el menú de la izquierda ([[conversations]]). Su menú tiene: «Todas las Conversaciones», «Menciones» ([[mentions]]), «No Atendidas» ([[unattended]]), «Vista de bandeja» ([[inbox_view]], si tu empresa la tiene), «Agentes de IA» ([[ai_conversations]], lo que atienden los agentes de IA), «Chat interno» (si está encendido; sus conversaciones solo salen ahí y en Menciones, no en Todas, Mías ni No asignadas, y no cuentan en sus números), «Carpetas» (tus filtros guardados, si tienes), «Equipos» (si hay equipos), las «Bandejas de Entrada» agrupadas por canal y «Etiquetas».
- Los documentos, imágenes y videos de la conversación entran solos al expediente del cliente; clic derecho sobre un mensaje › «Guardar en el expediente» guarda lo demás (un audio). Ver [[expediente_cliente]].

## Cómo se hace
### Encontrar una conversación
1. Arriba de la lista elige la pestaña: «Mías», «No asignadas» o «Todas»; el Administrador y el Supervisor ven «No asignadas ▾» con un menú para escoger «Sin asignar» o «En campaña» (cada una con su número; cuadran con Informes › Conversaciones › En vivo, [[reports_live]], y cada número de ahí abre esta lista ya filtrada).
2. Con el botón «Ordenar conversaciones» eliges el «Estado» (Abiertas, Resueltas, Pendientes, Pospuestas o Todas) y «Ordenar por»: «Última actividad» (más recientes o más antiguas primero), «Creado en» (más recientes o más antiguas primero), «Prioridad» (más alta o más baja primero) o «Respuesta pendiente» (más largo o más corto primero).
3. Para ver un solo canal, equipo o etiqueta, elígelo en el menú.
4. Para buscar por texto, arriba de la lista pulsa «Buscar mensajes en conversaciones»: escribe 3 o más letras y ve los resultados en las pestañas «Todos», «Contactos», «Conversaciones» y «Mensajes». Sirve el número de conversación, el correo, el teléfono o un pedazo del mensaje.

### Filtrar y guardar el filtro en Carpetas
1. Pulsa el ícono de embudo «Filtrar conversaciones».
2. Arma las condiciones con «Agregar filtro» y únelas con «Y» u «O». Puedes filtrar por: «Estado», «Nombre del asignado», «Nombre del buzón» (la bandeja), «Nombre del equipo», «Identificador de la conversación», «Nombre de la campaña», «Etiquetas», «Idioma del navegador», «Nombre del país», «Enlace de referencia», «Creado en», «Última actividad» y los atributos personalizados.
3. Pulsa «Aplicar filtros». Con «Limpiar filtros» (la X roja) quitas todo.
4. Para guardarlo, pulsa el ícono de guardar «Guardar filtro», ponle nombre en «Nombra este filtro» y guárdalo: queda en «Carpetas» del menú.
5. Dentro de una carpeta: «Editar carpeta» cambia sus condiciones («Actualizar carpeta») y «Eliminar filtro» la borra.

### Responder o dejar una nota privada
1. Abre la conversación; abajo está la caja para escribir.
2. En «Responder» el mensaje le llega al cliente. En «Nota privada» solo lo ve tu equipo (el botón dice «Agregar nota»).
3. Shift + Enter hace un salto de línea. Escribe «/» para insertar una respuesta predefinida.
4. En una nota privada escribe @ y el nombre de un compañero para mencionarlo: le llega un aviso y la conversación sale en su «Menciones».
5. Con los botones de abajo eliges un emoji, adjuntas archivos («Adjuntar archivos», también arrastrándolos; hasta 16 MB, o lo que Kontrolya le haya dado a tu cuenta, y solo documentos, imágenes, audio y video: nada de .exe, .zip ni archivos con macros), grabas audio («Grabar audio», según el canal), prendes o apagas tu firma y, en WhatsApp, eliges una plantilla con «Plantillas de Whatsapp».
6. Si la conversación es de otra persona, arriba de la caja sale «Esta conversación no está asignada a ti…» con el botón «Asignar a mí».

### Ver qué atiende un agente de IA
1. Cada conversación tiene, aparte del «Responsable» (siempre una persona, y la IA nunca lo cambia), el bloque **«Agente IA»** arriba del panel de la derecha (desde el 18 de diciembre de 2026 va todo junto ahí; antes había un campo en «Acciones de la conversación»). Dice quién la atiende ahora (Atención a clientes, Atención a prospectos, Vendedor de campaña con el nombre de la campaña, Seguimiento IA, Cobranza o un agente a medida) o «Sin agente IA». Pueden estar los dos: una persona responsable y un agente trabajando.
   - **«La atiendo yo»**: pausa a la IA (agente listo, campaña o Seguimiento IA) y **te asigna la conversación**, así pasa a tu «Mías» y sale de «No asignadas › En campaña». Pide poder tomar las sin asignar (o asignar a otra persona, si ya era de alguien). La IA se reanuda desde su renglón.
   - Dentro del bloque: el botón «Delegar seguimiento» (Seguimiento IA) y un renglón por agente con su estado, el próximo recordatorio, «No escribirle», «Pausar» o «Reanudar», y «Ver la campaña» o «Ver el agente».
   - Un agente a medida se ve con «Ver sus seguimientos», que abre la vista anterior.
2. En la lista, la tarjeta lleva la etiqueta «🤖» con el agente.
3. Arriba de la lista, junto a «Abiertas», el combo «Agente IA»: «Ambos» (todas, sin filtrar), «Solo agente IA» (la atiende la IA y no tiene responsable), «Atendidos por personas» (tiene responsable, tenga o no agente de IA) o un agente (todas las suyas, con o sin responsable, y cuántas tiene). Se combina con Mías, No asignadas y Todas, y se recuerda. En el menú, «Agentes de IA» abre la lista con «Solo agente IA».
4. Las de campaña nacen sin responsable mientras las atiende la IA (no llenan «Mías» del dueño de la campaña) y la asignación automática no se las da a nadie; cuando la IA la entrega (le interesa, pide una persona, cita), se asigna. Si la IA termina sin entregarla y nadie la tiene, se resuelve sola; si el contacto vuelve a escribir, se reabre.
5. **«En campaña»** (desde el 18 de diciembre de 2026; se elige en el menú de «No asignadas ▾», que recuerda lo último que escogiste): las conversaciones sin responsable que una campaña sigue atendiendo, contestaran o no, van aparte y **no se mezclan** con «No asignadas» ni «Todas» (ni cuentan en sus números). Solo la ven el Administrador y el Supervisor (es de marketing); los demás roles no ven esas conversaciones hasta que se les asignan. En cuanto la conversación se le asigna a alguien (la IA la entrega o alguien la toma), pasa a su «Mías». Si la campaña deja de atenderla sin asignarla, pasa a «No asignadas». Al buscar mensajes sí aparecen. Las que nunca contestaron se resuelven solas a los días que diga la campaña (3 por omisión; ver [[campanas_eventos]]).

### Asignar, etiquetar y resolver
1. En el panel derecho, en «Acciones de la conversación», cambia el «Responsable» («Asignar a mí» te la pasa a ti), el «Equipo asignado», la «Prioridad» (Ninguna, Urgente, Alta, Media o Baja) y las «Etiquetas de la conversación». Ahí también está «Embudo de contactos» para poner la conversación en un embudo.
2. También con clic derecho sobre la conversación en la lista: «Marcar como no leído», «Marcar como resuelto», «Marcar como pendiente» o «Reabrir conversación» (según su estado), «Posponer» (hasta la próxima respuesta, mañana o la próxima semana), «Prioridad», «Asignar etiqueta», «Asignar responsable» y «Asignar equipo».
3. Cuando termines, pulsa «Resolver» arriba a la derecha. Su flechita trae «Posponer hasta» (próxima respuesta, una hora, mañana, la próxima semana, el próximo mes o «Personalizado…») y «Marcar como pendiente». Una resuelta se vuelve a abrir con «Reabrir»; una pendiente o pospuesta, con «Abrir».
4. Junto a «Resolver» están «Bloquear contacto» (ya no te llegan avisos de sus conversaciones nuevas; se quita con «Desbloquear contacto») y «Enviar transcripción» (manda la conversación por correo).

### Cambiar varias conversaciones a la vez
1. En la lista, pasa el mouse sobre la foto de cada conversación y marca su casilla.
2. Arriba sale «N conversaciones seleccionadas» con: «Asignar etiquetas», «Cambiar estado», «Asignar responsable» y «Asignar equipo».
3. Solo se seleccionan las conversaciones que se ven en la página.

### Ligar a un caso
1. En el panel derecho, el botón «+ Crear caso» crea un caso ligado a esta conversación; si el contacto ya tiene casos dice «Casos (N)» y ahí los ves o creas otro.
2. Desde el caso, «Conversaciones N ▾» liga o agrega conversaciones del contacto. En cada conversación ligada, «Mover a otro caso…» la pasa a otro caso y «Hacer principal» la deja como la principal del caso.
3. Desde la conversación: en «Acciones de la conversación», «Casos» enseña los casos a los que está ligada (principal o adicional) con «Mover a otro caso» y «Desligar del caso». Si era la principal, la adicional más antigua del caso pasa a principal; si no hay, el caso se queda sin conversación principal (te lo avisa). Un caso cerrado solo se enseña.

### Menciones
1. Entra a Conversaciones › Menciones.
2. Salen las conversaciones donde un compañero te mencionó con @ en una nota privada.
3. Tienen las mismas pestañas, orden y estado que «Todas las Conversaciones».

### Llamar por WhatsApp
1. En la conversación de WhatsApp del cliente, arriba a la derecha, pulsa «Llamar» («Llamar al cliente por WhatsApp desde el navegador»). También puedes pedírselo a Dali: «llámale a Mario por WhatsApp».
2. La llamada sale de tu navegador: la primera vez permite el micrófono. Abajo aparece «Llamada de WhatsApp» con «Sonando…», «Colgar» y «Silenciar».
3. Si el cliente todavía no permite llamadas, se le envía por WhatsApp la solicitud con el botón «Permitir llamadas» y cuando acepta te avisa, por ejemplo «Mario permitió que le llames por WhatsApp. Ya puedes llamarle.». WhatsApp deja pedirlo máximo 1 vez al día y 2 por semana.
4. Cuando un cliente te llama, suena y sale «Te están llamando…» con «Contestar» y «Rechazar». La pestaña de Kontrolya debe estar abierta para que suene.
5. La llamada queda como burbuja en la conversación (contestada o perdida, duración y, si la bandeja graba, la grabación).

### No atendidas
1. Entra a Conversaciones › No Atendidas.
2. Salen las conversaciones donde el cliente escribió y nadie le ha contestado después. También las que un agente de IA pasó a una persona («te paso con un asesor»): siguen aquí hasta que una persona le conteste.
3. Sale de esta lista en cuanto le llega al cliente una respuesta: de una persona, de un agente de IA o de un bot, también si se contestó desde el teléfono. No cuentan como respuesta las notas privadas, las respuestas automáticas de una automatización ni los mensajes de campaña.
4. El detalle de cuánto lleva esperando cada una está en Informes › Conversaciones › Análisis de conversaciones › «Sin atender ahora» ([[conversation_analysis]]); si la bandeja tiene escalamiento, se avisa y escala sola ([[bandejas_integraciones]]).

## El panel de la derecha
- Se abre y cierra con el nombre del contacto, arriba de la conversación.
- Arriba: el contacto y, bajo su nombre, su organización (con liga a su página) o, si no tiene, el botón «Convertirlo en prospecto» (abre la misma ventana de la ficha del contacto; sale si puedes editar organizaciones). La empresa del contacto es su organización: el campo «Empresa» ya no se usa. Luego sus datos (correo, teléfono, identificador, redes), el aviso si pidió no ser contactado o si su correo rebotó, y su puntuación de prospección si la tiene. Los íconos son: «Editar», «Crear tarea» y «+ Cotización» (si tu empresa usa casos), «Programar mensaje» y «Notas»; en «···» está «Fusionar contacto» (si puedes editar en Clientes) y «Eliminar contacto» (solo el Administrador). El ícono junto al nombre abre la ficha en otra pestaña.
- Los botones «Delegar seguimiento» (un agente IA le da seguimiento) y el de casos.
- Secciones que se abren y se pueden reordenar arrastrando: «Acciones de la conversación» (con el embudo de contactos, responsable, equipo, prioridad y etiquetas), «Participantes de la conversación» (quién la sigue; «Unirse a la conversación» te agrega y te llegan sus avisos), «Información de la conversación», «Atributos del contacto», «Conversaciones anteriores» y «Macros».

## Reglas y límites
- Archivos (2026-12-11): lo que mandas pesa hasta 16 MB (Kontrolya puede darle más a tu cuenta, hasta 100 MB; se pide a Kontrolya) y solo documentos, imágenes, audio y video. Aunque tu cuenta tenga más, el canal manda si acepta menos: WhatsApp imágenes hasta 5 MB, audio y video hasta 16 MB y documentos hasta 100 MB; el correo hasta 25 MB; el SMS 5 MB. Si te pasas sale, por ejemplo, «WhatsApp no acepta videos de más de 16 MB. Mándale una liga o un archivo más ligero.». En las notas privadas solo cuenta el tope de tu cuenta. Si el cliente manda un programa, un comprimido o algo de más del tope de tu cuenta, su mensaje entra pero el archivo no se guarda («Archivo no guardado por seguridad» o «Archivo muy grande»: pídele que lo mande por otro medio). Si tu empresa llegó a su límite de almacenamiento, no podrás adjuntar hasta que el Administrador libere espacio ([[tu_empresa]] › «Almacenamiento y archivos»).
- Las llamadas solo funcionan en bandejas de WhatsApp con la API oficial (Cloud API) y con las llamadas activadas en Ajustes › Bandejas de entrada › la bandeja › pestaña «Llamadas» (ahí se elige «Entrantes y salientes», «Solo entrantes» o «Solo salientes»). Solo llaman los usuarios de esa bandeja y los administradores.
- La búsqueda pide al menos 3 caracteres.
- Si tu empresa ocultó los filtros a los agentes, solo el Administrador ve el botón «Filtrar conversaciones».
- La lista carga de 25 en 25; al bajar se cargan más.

## Preguntas frecuentes
- WhatsApp no me deja escribir: pasaron más de 24 horas desde el último mensaje del cliente. Sale «Solo puedes responder a esta conversación usando un mensaje de plantilla debido a restricción de ventana de 24 horas». Manda una plantilla aprobada con el botón «Plantillas de Whatsapp»; cuando el cliente conteste, ya puedes escribir libre.
- ¿Se puede mencionar a alguien en el chat con un cliente? Sí, pero en una nota privada: cambia a «Nota privada», escribe @ y el nombre del compañero. El cliente no la ve; a tu compañero le llega un aviso y la conversación sale en su «Menciones». En un mensaje normal al cliente no se menciona. Para hablar entre el equipo sin conversación de por medio está el Chat interno.
- ¿Diferencia entre Menciones y No Atendidas? Menciones: donde alguien te mencionó con @. No Atendidas: las que esperan respuesta (el cliente escribió y nadie, ni persona ni IA, le contestó).
- Vista de bandeja: tus avisos (asignaciones, menciones, mensajes nuevos) en una lista; se explica en su propia guía.
- Programar un mensaje: el ícono de reloj del panel, o pídeselo al asistente («mándale mañana a las 9 que ya está su cotización»).
- ¿Cómo veo la lista más amplia? El ícono «Cambiar el diseño», junto a la búsqueda, cambia entre la lista angosta y la ancha.

## Quién puede
Según el nivel de Conversaciones del rol: «Todo» y «Ve todo (sin cambiar)» ven todas, pero con «Ve todo (sin cambiar)» solo se mira: no hay caja para contestar (sale «Tu rol solo te deja ver esta conversación…»), ni Resolver, etiquetas, prioridad, equipo, tablero ni selección en lote (en «Interno» sí escribe); «Solo lo suyo» ve solo las asignadas a él (sin la pestaña «Todas») y «No asignadas» solo si su rol puede tomar lo que no tiene dueño. Asignar a otra persona pide el permiso «Asignar a otra persona»; sin él solo puedes tomarla para ti (sale «Tu rol no permite asignar a otra persona.»): en «Asignado» solo sales tú, y en lote no está «Asignar». El rol Consulta no entra a Conversaciones.
