---
key: campanas_invitar_eventos
title: Eventos (invitar con una campaña, lista de asistentes y captar en la expo con NFC)
areas: [campaigns]
keywords: [no invitar, volver a invitar, evento, eventos, invitados, confirmo, asistio, check-in, importar csv, registrado, palabra clave, nfc, etiqueta nfc, acercar el celular, expo, feria, stand, gafete, captar, wa.me, curso, demostracion, webinar, cupo, cerrar evento, reabrir evento, no asistio, quitar del evento, eliminar evento, campana para invitar, invitar a un evento, invitacion, asistentes, confirmo su asistencia, quien va a ir]
pages: [campaigns, events, contacts, inboxes]
sources: [app/javascript/dashboard/views/campaigns2/*.vue, app/services/tracking_campaigns/event_reminder*.rb, app/javascript/dashboard/views/events/*.vue, app/javascript/dashboard/views/events/eventHelpers.js, app/javascript/dashboard/i18n/locale/es/events.json, app/controllers/api/v1/accounts/events_controller.rb, app/controllers/api/v1/accounts/event_capture_links_controller.rb, app/models/event*.rb]
part_of: campanas_eventos
reviewed: 2026-12-17
---
## Para qué sirve
Invitar a una feria, curso, webinar o demostración con una campaña, crear el evento, llevar la lista de quién confirmó y asistió, y captar contactos con NFC.

## Lo común a todas las campañas
1. En Campañas › De agentes IA ([[campaigns]]) pulsa «Agregar campaña» y elige el tipo; ya no se cambia.
2. Llena las pestañas. Abre en modo rápido; «Ver todos los ajustes», arriba a la derecha, enseña lo demás.
3. En «Pruébalo y lanza» la pruebas («Simular la campaña», «Chatear» o «Prueba real») y la lanzas con «Guardar y poner en curso».
- Por WhatsApp hace falta el módulo «Agentes de IA»; por correo no.
- Si la lanzaste y no sale, casi siempre es el horario: sin horario en la bandeja solo sale de 9 a 19 h, de lunes a viernes.
- El detalle de cada pestaña, cómo se prueba, los resultados, pausar y terminar está en la guía «Campañas» ([[campanas_eventos]]).

## Cómo se hace

### Campaña para invitar a un evento (Invitar)
**Nombre de la campaña y nombre del evento.** Arriba, junto al título, va el «Nombre de la campaña»: solo lo ven ustedes en la lista de campañas y en Resultados; el contacto nunca lo ve. Si lo dejas vacío se arma solo con el tipo y el evento o lo que ofreces (por ejemplo «Invitar — Expo Industrial») y se actualiza si cambias el evento. Lo que la IA y los mensajes dicen es el nombre del EVENTO (se cambia con «Editar evento» o en Eventos) o, en Ofrecer, lo que ofreces.

Invitar se arma con las mismas pestañas y palabras que Comunicar, más «Cómo confirma». Una campaña nueva abre en **modo rápido**; «Ver todos los ajustes», arriba a la derecha, enseña lo demás. Un borrador que abres con «Modificar» muestra todos los ajustes. Sus pestañas:
- **La campaña**: «Nombre de la campaña», «¿Por dónde sale?» y «¿A qué evento invitas?»: lo eliges y se ven su fecha, lugar, liga y cupo (la IA ya los sabe). «+ Crear evento» y «Editar evento» abren el formulario ahí mismo, sin salir de la campaña.
- **A quién**: En «Asistentes de un evento» puedes elegir OTRO evento (la expo pasada) sin cambiar al que invitas. Abajo, los contadores «Le llega», «Ya está en otra conversación con un agente», «Sin teléfono o correo válido» y «Quitados por ti» filtran la lista (otro clic, todos); la lista va por páginas de 50 con buscador (nombre, teléfono, correo o empresa) y el motivo de los que no les llega. La casilla de cada uno lo quita o lo regresa; «Quitar de la campaña (N)» y «Regresar (N)» lo hacen con todos los del filtro o la búsqueda, y «Descargar lista» baja en CSV lo que estás viendo. Se revisan hasta 20,000 contactos (igual en todos los tipos de campaña). Abajo, «Reglas de envío» (descanso, horario hábil, tope por día) con la bandeja de donde vienen ([[bandejas_integraciones]]); con todos los ajustes se cambian solo para esta campaña: «No escribirle si otra campaña le escribió hace menos de N días» y «Contar también las campañas de otros canales».
- **Mensajes**: «La invitación y sus recordatorios»: el «Nombre que ve el cliente» (vacío, a nombre de tu empresa), cuántos recordatorios si no contesta y cada cuánto, cuándo sale y sus plantillas o correos. «La información completa» (WhatsApp): lo que se le manda cuando le interesa. «Antes del evento» (cada texto, con la ventana abierta: «La IA lo escribe al momento», con lo que platicó ese contacto, o «Mensaje fijo» con {{nombre}} {{evento}} {{cuando}} {{lugar}} {{liga}}, que puedes redactar con Dali): un día antes (a los que confirmaron y, con un texto de última invitación, a los que no han contestado) y una hora antes (solo confirmados, con la liga); nunca a quien dijo que no. En WhatsApp, pasadas 24 h solo salen con plantilla (Meta la cobra). Abajo de cada plantilla eliges de dónde sale cada variable: nombre del contacto, nombre del evento, fecha, lugar, «Liga del evento», un texto fijo o «La IA (con el texto del aviso)»; la vista previa enseña cómo queda.
   - «Si contesta y luego se calla» sale con todos los ajustes; en modo rápido queda lo recomendado. En WhatsApp, abajo de las plantillas que marques eliges de dónde sale cada variable, igual que en la plantilla del primer mensaje.
- **Cómo confirma**: «Aquí en la plática» o «Se registra por su cuenta»; en el segundo van juntas la liga de registro y la palabra clave. En WhatsApp, la liga de registro sale sola al final de «la información» aunque no la escribas en el texto (igual en Ofrecer, Reactivar y Recordar con su liga de compra o pago).
  - En la plática, «me interesa» todavía no cuenta: la IA le pide que confirme. Cuando dice que sí va, o escribe la palabra clave, queda como «Confirmó» en el evento.
  - Después de confirmar, la IA le sigue contestando sus dudas. Si dice que al final no va, queda como «Canceló», se le quita la etiqueta y se le pregunta si lo invitamos al próximo. La «Prueba real» no apunta a nadie en el evento.
- **Qué sabe**: costo, para quién es y para quién no, qué se verá, «Preguntas y objeciones autorizadas» y «Ligas». Con todos los ajustes: qué otras fuentes consulta y, al final, «Si preguntan por lo que vendes, ¿dónde busca la IA?» (no es el precio del evento, que va en «Costo»: es por si un invitado pregunta por tus productos o servicios).
- **Cómo platica**: qué hace si no sabe algo, a quién pasa al que pide una persona, «Lo que contesta en cada momento» y, con todos los ajustes, lo demás de la lista de arriba.
- **Imágenes y archivos** (con todos los ajustes): el flyer, el programa o el mapa, cada uno con qué es y cuándo va. Lo que llevan los correos se pone en «Mensajes».
- **Tu empresa** (con todos los ajustes): igual que tu empresa o distinto en esta campaña, y la firma en correo. Cada campaña nueva empieza igual que tu empresa: no hereda el nombre, el tono ni las indicaciones de la anterior.
- **Pruébalo y lanza**: cuándo sale de verdad (termina sola al empezar el evento), lo que falta con «Corregir en…» y, con todos los ajustes, los límites. A la derecha, las pruebas: los «Casos» se corren con «Correr todos» o uno por uno y sus resultados se quedan aunque cambies de paso; si cambias la campaña te avisa que los vuelvas a correr, y la revisión dice si no los has corrido o alguno salió mal, sin impedir lanzar; «Chatear» y «Más pruebas».

### Crear un evento
1. Entra a Campañas › Eventos y pulsa «Nuevo evento».
2. Escribe el «Nombre» y elige el «Tipo» (Feria, Curso, Demostración, Webinar u Otro) y el «Estado» (Borrador, Abierto o Cerrado; viene en Abierto).
3. «Inicia» (obligatorio) y, si quieres, «Termina», «Lugar», «Enlace (si es en línea)», «Cupo», «Responsable» y «Descripción».
4. Pulsa «Guardar».
5. En la lista ves cada evento con su fecha, cuántos están como Invitado, Confirmó y Asistió, y su estado. Puedes buscar con «Buscar por nombre o lugar» y filtrar con «Todos los estados».

### Llevar la lista del evento
1. Abre el evento. Las pestañas «Todos», «Invitado», «Confirmó», «Asistió», «No asistió» y «Canceló» filtran la lista; «Buscar contacto» busca en ella.
2. En «Agregar como» eliges el estado y agregas con «Agregar contacto» o con «Agregar un segmento» (elige el segmento y pulsa «Agregar»). Si alguien ya estaba, no se duplica ni cambia su estado.
3. También puedes bajar la «Plantilla CSV» y usar «Importar»: columnas contacto (correo o teléfono) y estado (invitado, confirmó, asistió, no asistió, canceló). Si ya está, se le cambia el estado; las filas con error se reportan con su renglón.
4. El día del evento pulsa «Asistió» en cada contacto, o cambia su estado en la lista. La «x» («Quitar del evento») lo saca de la lista.
5. Al terminar, «Cerrar evento»: los que confirmaron y no llegaron quedan como «No asistió». Con el evento cerrado ya no se agregan contactos; «Reabrir» lo vuelve a abrir.
6. Arriba también están «Editar» y el bote («Eliminar evento»): se borra el evento y su lista, los contactos no se borran.
7. Abajo, «Campañas de este evento» muestra las campañas que lo usan.

### Captar en la expo «acercando el celular» (NFC)
1. Abre el evento y baja a «Acercar el celular (NFC)»; pulsa «Nuevo enlace».
2. Elige el WhatsApp que recibe, el vendedor (opcional: los prospectos de ese enlace se le asignan a él) y el mensaje que el cliente va a enviar. Se le agrega solo un código «Ref …» para reconocerlo. Pulsa «Crear enlace».
3. Graba el enlace en una etiqueta NFC (sticker o tarjeta NTAG213/215): en Chrome de Android pulsa «Grabar en etiqueta» y acerca la etiqueta a la parte de atrás del teléfono; en iPhone usa «Copiar enlace» y grábalo con una app como NFC Tools.
4. Pégala en el mostrador («Acerca tu celular») o en el gafete de cada vendedor (un enlace por vendedor).
5. El cliente acerca su celular, se le abre WhatsApp con el mensaje listo y lo envía. Queda en el evento como «Asistió», su conversación con la etiqueta del evento (evento-…) y, si el enlace es de un vendedor y nadie la atiende, asignada a él. Como él escribió primero, le puedes contestar libremente.
6. Desde el teléfono también se lo puedes pedir a Dali: «quiero grabar la etiqueta NFC de la Expo Industrial para Ana». Dali arma la tarjeta (evento, WhatsApp, vendedor y mensaje); al confirmar, toca «Grabar en etiqueta» y acerca la etiqueta (en iPhone, «Copiar enlace»). «¿Cuántos captamos en la expo?» también lo contesta.
7. En cada enlace ves cuántos se captaron. «Probar» abre el enlace para revisarlo; «Borrar» lo quita (las etiquetas que ya lo tengan dejan de ligar al evento).

## Dudas frecuentes
- ¿Una campaña puede tomar a los que asistieron? Sí: en «¿Es de un evento?» elige el evento y «Asistió». Si es continua, entra cada contacto en cuanto lo marcan.
- No me sale «Nuevo enlace» en el NFC: hace falta una bandeja de WhatsApp con número («Necesitas una bandeja de WhatsApp con número para crear el enlace.») y poder cambiar en Campañas.
- ¿Qué teléfonos leen la etiqueta NFC? iPhone XS o más nuevo (la lee solo) y Android con NFC encendido. Si alguno no la lee, el mismo enlace sirve como QR.
- ¿Puedo pasar mi número al cliente acercando los celulares? No: los teléfonos no comparten contactos así con la plataforma. Por eso es al revés: el cliente te escribe y así quedan su número y su permiso.
- Solo cuenta el primer mensaje de la conversación: si el cliente ya te había escrito antes, no se vuelve a ligar.

## Quién puede
Depende del área Campañas del rol. El Administrador y los roles con Campañas en «Todo» crean campañas y eventos. Con «Ve todo (sin cambiar)» (el Supervisor, por omisión) solo se mira: en Eventos no salen «Nuevo evento», «Editar», «Importar», «Cerrar evento», «Agregar como» ni los botones de cada contacto. Vendedor, Técnico / Soporte y Consulta no entran por omisión. Página web y SMS son solo del Administrador (ver, crear, editar y eliminar). Al agregar contactos a un evento (por segmento o CSV) solo entran los contactos que tu rol puede ver en Clientes.
