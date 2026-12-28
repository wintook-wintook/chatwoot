---
key: bandejas_integraciones
title: Bandejas, integraciones y equipos
areas: [settings]
keywords: [gmail, conectar gmail, acceso bloqueado, redirect_uri_mismatch, error 400, contrasena de aplicacion, imap, smtp, reglas de envio, descanso entre campanas, tope por dia, calentar dominio, buenas practicas, escalamiento, escalar, escalada, nivel 1, nivel 2, quien atiende lo escalado, cliente sin respuesta, nadie le contesta, bandeja, bandejas, bandeja de entrada, canal, canales, agregar canal, otro canal, nuevo canal, agregar bandeja, conectar whatsapp, whatsapp, whatsapp cloud, unoapi, twilio, correo, email, sitio web, chat del sitio, widget, telegram, messenger, instagram, tiktok, line, sms, canal api, horario de atencion, saludo, encuesta de satisfaccion, csat, formulario previo al chat, eliminar bandeja, integracion, integraciones, webhook, api, token de acceso, crm, crm administrativo, kontrolya crm, erp, contpaqi, sistema administrativo, conectar con otro sistema, openai, panel de aplicaciones, dialogflow, traductor, equipo, equipos, crear equipo, asignacion automatica, quien atiende, diagnostico, diagnostico de whatsapp, whatsapp no recibe, whatsapp no envia, reconectar, reconectar con meta, permiso de meta, token vencido, suscribir, copiar diagnostico, error de meta, mensaje fallido, llamadas]
pages: [settings, inboxes, integrations, teams, profile, account_settings]
sources: [app/javascript/dashboard/routes/dashboard/settings/inbox/**/*.vue, app/javascript/dashboard/routes/dashboard/settings/integrations/**/*.vue, app/javascript/dashboard/routes/dashboard/settings/teams/**/*.vue, config/integration/apps.yml, config/features.yml, app/javascript/dashboard/i18n/locale/es/inboxMgmt.json, app/javascript/dashboard/i18n/locale/es/integrations.json, app/javascript/dashboard/i18n/locale/es/teamsSettings.json, app/javascript/dashboard/i18n/locale/es/whatsappHealth.json, app/controllers/api/v1/accounts/whatsapp/health_checks_controller.rb]
reviewed: 2026-12-28
---
## Para qué sirve
- Una bandeja de entrada es donde llegan y se atienden las conversaciones de un canal: un número de WhatsApp, un correo, el chat del sitio web, una red social, etc. Cada canal conectado es una bandeja.
- Integraciones conecta la plataforma con otras herramientas (otro sistema, un CRM, OpenAI…) y activa algunos agentes.
- Equipos agrupa usuarios (por ejemplo «Ventas» o «Soporte») para asignarles conversaciones.

## Dónde está
Ajustes › Bandejas de Entrada ([[inboxes]]), Ajustes › Integraciones ([[integrations]]) y Ajustes › Equipos ([[teams]]). Solo las ve el Administrador.
- En Bandejas de Entrada hay una búsqueda («Buscar bandejas...») y un filtro por canal («Todos los canales», «Sitio web», «WhatsApp», «Correo electrónico», «Messenger», «Instagram», «SMS de Twilio», «Telegram», «LINE», «Canal API», «SMS»). Cada bandeja tiene los botones «Ajustes» y «Eliminar».

## Cómo se hace
### Agregar otro canal (una bandeja nueva)
1. Entra a Ajustes › Bandejas de Entrada y pulsa «Añadir Bandeja de Entrada».
2. Elige el canal: Website (chat del sitio web), Messenger, Instagram, WhatsApp, SMS, Email, API, Telegram, Line o TikTok. Los que tu cuenta no tiene activados salen apagados y no hacen nada al pulsarlos; para activarlos hay que pedirlo a soporte de la plataforma.
3. Llena los datos que pide el canal:
   - WhatsApp: en «Proveedor de la API» elige «WhatsApp Cloud», «Twilio» o «Unoapi» (y, si está disponible, «Conexión con Facebook (Embedded Signup)»). En WhatsApp Cloud se piden «Nombre de la bandeja», «Número de teléfono» (con + y lada), «ID del número de teléfono», «ID de la cuenta de negocio» y «API Key».
   - Email: elige «Microsoft», «Google» u «Otros proveedores». Si al elegir «Google» sale «Acceso bloqueado» o «Error 400: redirect_uri_mismatch», conecta ese Gmail por «Otros proveedores» (ver «Conectar un Gmail por Otros proveedores»).
   - Website: «Nombre del sitio web», «Dominio del sitio web», color y mensajes de bienvenida.
   - API: «Nombre del canal» y «URL del webhook». Sirve para conectar un canal que no está en la lista.
   - Telegram: el «Token del bot». SMS: Twilio o Bandwidth.
4. En «Agentes» elige quién atiende la bandeja (al menos uno) y pulsa «Agregar agentes». Solo ellos ven y contestan sus conversaciones.
5. Sale «¡Tu bandeja está lista!». En el chat del sitio web copia el código que se muestra y pégalo en tu página; en WhatsApp Cloud copia la «URL del webhook» y el «Token de verificación del webhook» para ponerlos en Meta. Luego «Más ajustes» o «Ir a la bandeja».

### Conectar un Gmail por «Otros proveedores» (contraseña de aplicación)
Sirve cuando «Google» marca «Acceso bloqueado: la solicitud de esta aplicación no es válida» o «Error 400: redirect_uri_mismatch». Ese error no es de tu cuenta ni de tu correo: la conexión con Google de la plataforma todavía no tiene dada de alta esa dirección (lo arregla soporte de la plataforma en Google). Mientras, el mismo Gmail funciona así:
1. En el Gmail que vas a conectar, entra a tu cuenta de Google › «Seguridad» y activa la «Verificación en 2 pasos» (sin ella no aparecen las contraseñas de aplicación).
2. En la misma cuenta de Google busca «Contraseñas de aplicaciones», escribe un nombre (por ejemplo «Kontrolya») y pulsa «Crear». Copia la contraseña de 16 letras que sale (solo se ve una vez). Es distinta a la contraseña normal del correo.
3. Si en Gmail › Configuración › «Ver todos los ajustes» › «Reenvío y correo POP/IMAP» aparece «Acceso IMAP», déjalo habilitado (en muchas cuentas ya no aparece porque siempre está activo).
4. En Kontrolya: Ajustes › Bandejas de Entrada › «Añadir Bandeja de Entrada» › Email › «Otros proveedores». Llena «Nombre del canal» y en «Correo electrónico» el Gmail, y pulsa «Crear canal de correo». Agrega a los agentes que lo atienden.
5. Abre la bandeja nueva (el engrane en Ajustes › Bandejas de Entrada) › pestaña «Configuración»:
   - «Activar IMAP en esta bandeja» (para recibir): «Servidor» `imap.gmail.com`, «Puerto» `993`, «Usuario» el Gmail completo, «Contraseña» la de aplicación (paso 2), «Activar SSL» prendido. Pulsa «Guardar ajustes IMAP».
   - «Activar SMTP en esta bandeja» (para enviar): «Servidor» `smtp.gmail.com`, «Puerto» `587`, «Usuario» el Gmail completo, «Contraseña» la de aplicación, «Dominio» `gmail.com`, «Cifrado» STARTTLS. Pulsa «Guardar ajustes SMTP».
6. Mándate un correo de prueba a ese Gmail y contesta desde Kontrolya para revisar que entra y sale.
- Si marca error de usuario o contraseña: revisa que pusiste la contraseña de aplicación (no la normal) y el correo completo. Si quitas la verificación en 2 pasos o borras la contraseña de aplicación, la bandeja deja de recibir y enviar.
- Lo mismo sirve para un correo de Google Workspace (tu dominio en Gmail), con tu dominio en «Dominio».

### Cambiar los ajustes de una bandeja
En Ajustes › Bandejas de Entrada pulsa «Ajustes» de la bandeja. Tiene estas pestañas (algunas solo en ciertos canales):
- «Ajustes»: imagen y «Nombre de la bandeja», el saludo del canal («Activar el saludo del canal»), la «Activar encuesta de satisfacción (CSAT)», el «Centro de ayuda» ligado a la bandeja y, en el chat del sitio web, colores, bienvenida y «Tiempo de respuesta». Guarda con «Guardar».
- «Agentes»: quién atiende, «Activar la asignación automática» (reparte solas las conversaciones nuevas, por turnos entre los que están en línea) y «Permitir que el agente borre mensajes». Con la asignación automática prendida sale «Límite de asignación automática»: cuántas conversaciones abiertas de esa bandeja puede tener cada persona para seguir recibiendo por turnos; al llegar al tope ya no le toca hasta que resuelva alguna (vacío = sin tope). Pulsa «Actualizar» abajo del campo para guardarlo. El tope no impide asignar a mano ni al responsable fijo del contacto.
- «Escalamiento»: qué pasa cuando un cliente espera respuesta y nadie le contesta (ver «Escalar las conversaciones sin respuesta» abajo).
- «Reglas de envío» (solo WhatsApp y correo, desde el 15 de diciembre de 2026): las buenas prácticas para mandar campañas por esa bandeja; cada campaña nueva nace con ellas. Cada regla explica por qué existe y lo recomendado para ese canal, para que se lo puedas explicar al cliente. Son reglas de este sistema, no políticas de Meta (lo de Meta: [[campanas_comunicar]]):
  - **Descanso entre campañas:** «No escribirle si otra campaña le escribió hace menos de N días» (de fábrica 7). Solo cuenta a quien de verdad se le mandó un mensaje y, de fábrica, solo las campañas del mismo canal («Contar también las campañas de otros canales» lo cambia). Comunicar, Invitar y Recordar quedan fuera (un aviso, una invitación o un recordatorio de pago no deben esperar); se puede cambiar. Recomendado: WhatsApp 7 días (si Meta ve que el número satura, le baja la calidad); correo 3 a 7.
  - **Mandar solo en horario hábil** (de fábrica prendido): fuera del horario de la empresa la campaña espera a la siguiente hora hábil.
  - **Tope por día** por campaña (de fábrica sin tope): WhatsApp según el nivel del número en Meta (250, 1,000 o 10,000 al día; uno nuevo empieza en 250); correo con dominio nuevo 50 a 200, con Gmail u Outlook personal no más de 100.
  - **Calentar el dominio** (solo correo, necesita tope): el tope arranca en 50 y se duplica cada día.
  - Las ve todos; solo el Administrador las cambia. En la campaña, «Pruébalo y lanza» tiene el recuadro «Reglas de envío» con las cuatro juntas y de qué bandeja vienen; ahí se cambian solo para esa campaña (lo cambiado dice «Solo esta campaña», con «regresar al de la bandeja» y «Usar todas las de la bandeja»). «A quién» dice cuántos deja fuera el descanso. La revisión de «Pruébalo y lanza» dice qué reglas trae y, si la audiencia es una lista de contactos, cuántos se omiten por el descanso. Las campañas que ya existían se quedan con lo que tenían.
- «Horario de atención»: «Activar el horario de atención en esta bandeja», el «Mensaje para visitantes fuera de horario», la zona horaria y el horario de la semana. Guarda con «Guardar el horario de atención».
- «Formulario previo al chat» y «Diseño del widget»: solo en el chat del sitio web.
- «Configuración»: los datos técnicos del canal (por ejemplo, en WhatsApp, el «Token de verificación del webhook» y «Cambiar API Key»).
- «Diagnóstico» (solo WhatsApp Cloud): revisa con Meta por qué la bandeja no recibe o no envía (ver abajo).
- «Llamadas» (solo WhatsApp Cloud, si tu cuenta tiene las llamadas activadas). Las preguntas para calificar a un prospecto ya no van en la bandeja: las hace el agente «Atención a prospectos» (Agentes IA › Agentes listos › «Qué le preguntas», [[ready_agents]]). Tampoco sale la pestaña «Configuración del bot»: los agentes de IA se configuran en Agentes IA.
Si un administrador también quiere ver todas las bandejas, debe agregarse a cada una.

### Escalar las conversaciones sin respuesta
1. En Ajustes › Bandejas de Entrada abre la bandeja y entra a la pestaña «Escalamiento» (solo administradores). Cada bandeja (cada canal) lleva el suyo.
2. Marca «Escalar las conversaciones sin respuesta de esta bandeja».
3. «Nivel 1 · Aviso»: los minutos sin respuesta para avisar al responsable de la conversación (si no tiene, a su equipo o a los de la bandeja).
4. «Nivel 2 · Escalar»: los minutos para escalar y «Quién atiende lo escalado»: una «Persona» (solo de esta bandeja, para que pueda ver la conversación) o un «Equipo». Con «Además, asignarle la conversación» se le asigna; si el cliente tiene responsable fijo solo se avisa, no se reasigna.
5. Pulsa «Guardar». «Usar los tiempos sugeridos» pone 15 y 45 minutos (en correo, 4 h y 24 h). En la lista de bandejas sale la marca «Escalamiento: 15 / 45 min» en las que lo tienen.
Cómo funciona:
- Cuenta desde el primer mensaje del cliente sin respuesta, o desde que el agente de IA lo pasó a una persona (su «te paso con un asesor» no cuenta como respuesta). Se reinicia cuando alguien le contesta (la respuesta de un agente de IA sí cuenta). Si el cliente vuelve a escribir, empieza de nuevo.
- Es lo único que avisa y escala cuando nadie le contesta a un cliente, también después de que un agente listo o una campaña lo pasa a una persona: desde el 15 de diciembre de 2026 los agentes y campañas ya no tienen su propio plazo y heredan el de la bandeja. En sus pantallas solo sale si la bandeja lo tiene prendido (con sus tiempos) o no.
- Si la bandeja tiene «Horario de atención», solo cuenta el tiempo dentro del horario; si no, las 24 horas.
- Si lo atiende un agente de IA y no contesta en 5 minutos, se avisa ya en el nivel 1 («La IA no ha contestado…»): algo falló.
- Cada nivel avisa una sola vez por espera. Solo cuenta lo que empezó a esperar después de prenderlo (no avisa de golpe de las conversaciones viejas). Se revisa cada 5 minutos, sin IA.
- El aviso llega a la campanita (con aviso en pantalla) y como aviso en el teléfono a quien activó los avisos en Dali («Activar avisos en este teléfono» en /dali), aunque no lo haya pedido en su perfil; al tocarlo se abre la conversación. Quien atiende lo escalado debe activar los avisos en su teléfono. En la conversación queda una línea («Lleva 47 min esperando respuesta: se escaló a Luis y se le asignó») que no cuenta como respuesta, y la escalada lleva la etiqueta «escalada».
- Lo que está esperando y su nivel («Se avisó», «Escalada») se ve en Informes › Conversaciones › Análisis de conversaciones › «Sin atender ahora» ([[conversation_analysis]]). A Dali: «¿quién está esperando respuesta?», «¿qué se escaló hoy?».

### Revisar por qué WhatsApp no recibe o no envía (Diagnóstico)
1. En Ajustes › Bandejas de Entrada pulsa «Ajustes» de la bandeja de WhatsApp Cloud y abre la pestaña «Diagnóstico».
2. Pulsa «Ejecutar diagnóstico». Solo consulta a Meta, no cambia nada. Sale «Todo en orden.» o cuántos problemas y avisos hay, en tres grupos: «Recibir mensajes», «Enviar mensajes» y «Sistema», cada renglón con «Bien», «Atención», «Problema» o «No se pudo revisar».
3. Según lo que salga: «Suscribir ahora» (para que Meta nos mande los mensajes; pide confirmar), «Cambiar token» o «Abrir Meta».
4. «Copiar diagnóstico para soporte» copia el resultado para pegarlo en tu reporte.

### Reconectar WhatsApp con Meta
1. Si Meta rechazó el permiso, arriba de la bandeja sale un aviso rojo («WhatsApp perdió el permiso de Meta…»).
2. En la pestaña «Diagnóstico», en «Reconexión con Meta», pulsa «Reconectar con Meta». Se abre la ventana de Meta: entra con la cuenta que administra el negocio y elige el mismo número.
3. Queda la misma bandeja con el mismo número («Listo: la bandeja quedó reconectada.»). Si no hace falta, el apartado lo dice; úsalo solo si soporte te lo pide o si cambió la cuenta de Meta que administra el número.

### Eliminar una bandeja
1. Pulsa «Eliminar» en la bandeja.
2. Escribe el nombre de la bandeja para confirmar y pulsa «Sí, eliminar …».

### Crear un equipo
1. Entra a Ajustes › Equipos y pulsa «Crear nuevo equipo».
2. Escribe «Nombre del equipo» (mínimo 2 letras) y «Descripción del equipo». «Permitir asignación automática para este equipo.» viene marcada: las conversaciones se reparten solas.
3. Pulsa «Crear equipo».
4. Marca a los usuarios (al menos uno) y pulsa «Añadir usuarios». Luego «Finalizar».
Para cambiarlo después usa «Editar equipo» (detalles y usuarios). Para borrarlo pulsa «Eliminar» y escribe su nombre para confirmar.

### Activar una integración
1. Entra a Ajustes › Integraciones.
2. Busca la tarjeta y pulsa «Configurar». Cada tarjeta dice si está «Activada» o «Desactivada».
3. Llena los datos que pide y guarda. Según la integración verás «Conectar» / «Desconectar» o «Agregar nueva conexión» (por bandeja).

### Avisar a otro sistema con un webhook
1. Entra a Ajustes › Integraciones › Webhook › «Configurar».
2. Pulsa «Agregar nuevo webhook».
3. Escribe la «URL del Webhook» y marca los «Eventos»: «Conversación Creada», «Estado de la Conversación Cambiado», «Conversación Actualizada», «Conversación Resuelta», «Mensaje creado», «Mensaje actualizado», «Widget de chat en vivo abierto por el usuario», «Contacto creado», «Contacto actualizado».
4. Pulsa «Crear webhook». Cada vez que pase uno de esos eventos, la plataforma le avisa a esa dirección.

### Conectar el CRM administrativo
1. Entra a Ajustes › Integraciones y pulsa «Configurar» en «Kontrolya CRM Administrativo» (sincroniza los contactos).
2. Llena «Direccion Url Kontrolya» (la dirección de tu CRM) y «Access Token Kontrolya». La «Webhook URL» viene llena.
3. Guarda. Se prueba la conexión; si falla, revisa la dirección y el token. Para quitarla usa «Desconectar».
4. Para cambiar la dirección, el token o la Webhook URL ya conectada, pulsa «Editar» (junto a «Desconectar»; desde el 18 de diciembre de 2026): llega lleno con lo que tiene y, al «Guardar», vuelve a probar la conexión; si falla no cambia nada. Si cambias la Webhook URL, también se cambia en el webhook que se creó al conectar. Antes había que desconectar y volver a conectar.

## Integraciones de la lista
Activación Bot EVA, Activación agente seguimiento, Activación agente vendedor transaccional, Kontrolya CRM Administrativo (sincroniza contactos), Discourse (usa tu foro como base de conocimiento), Webhook (avisa a otro sistema cuando pasa algo), OpenAI (sugerencias de respuesta, resúmenes y reformular mensajes; arriba sale «IA de cortesía de Kontrolya» para activar una sola vez 16 días de IA sin tu llave, o cuántos días te quedan), Panel de aplicaciones (agrega pantallas de otro sistema con «Nombre» y «Punto final»), Dialogflow y Traductor de Google. Slack, Linear y Capitán solo salen si el servidor los tiene configurados.

## Límites
- No hay tarjeta de integración para CONTPAQi ni para un ERP. CONTPAQi solo existe como fuente de la Base de Conocimiento (ver guía base_conocimiento).
- Para otro CRM o sistema que no está en la lista: usa un Webhook (la plataforma le avisa), el canal API, o la API de la plataforma con el «Token de Acceso» de tu perfil y el «ID de la cuenta» de Ajustes › Tu empresa › «General» (al final, [[account_settings]]).
- Los canales apagados al agregar bandeja no los activa el Administrador de la cuenta: se piden a soporte.

## Dudas frecuentes
- ¿Cómo agrego otro canal? Ajustes › Bandejas de Entrada › «Añadir Bandeja de Entrada» y elige el canal (ver «Agregar otro canal»).
- Al conectar un Gmail con «Google» sale «Acceso bloqueado» o «Error 400: redirect_uri_mismatch»: conéctalo por «Otros proveedores» con una contraseña de aplicación (ver «Conectar un Gmail por Otros proveedores») y avisa a soporte de la plataforma para que den de alta la conexión con Google. Con otro proveedor de correo no pasa.
- ¿Cómo lo integro con un CRM administrativo? Con la tarjeta «Kontrolya CRM Administrativo» en Ajustes › Integraciones; para otro CRM, con un Webhook o la API.
- ¿Puedo ordenar las bandejas en el menú? Sí, con «Ordenar en el menú» en Ajustes › Bandejas de Entrada («Subir», «Bajar», «Restablecer», «Guardar»). Solo cambia tu menú, no el de los demás.
- Un usuario no ve las conversaciones de un canal: no está agregado a esa bandeja, o su rol solo le deja ver lo suyo.
- ¿Borrar un equipo borra conversaciones? No; solo les quita la asignación a ese equipo.
- Las plantillas de WhatsApp se dan de alta en Catálogos › Plantillas de WhatsApp ([[whatsapp_templates]]; guía [[respuestas_plantillas]]).
- Un mensaje de WhatsApp no salió: pasa el mouse sobre el mensaje fallido; el error de Meta sale en palabras claras (por ejemplo «Pasaron más de 24 h desde el último mensaje del cliente: usa una plantilla.»). Si dice que el permiso de Meta venció, reconecta la bandeja en su pestaña «Diagnóstico».
- WhatsApp dejó de recibir mensajes: corre el «Diagnóstico» de la bandeja antes de reportarlo a soporte.

## Quién puede
Solo el Administrador agrega y cambia bandejas, equipos e integraciones.
