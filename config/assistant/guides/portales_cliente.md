---
key: portales_cliente
title: Portales — Portal de servicio y Portal del cliente
areas: [service]
keywords: [portales, portal de servicio, portal del cliente, portal de soporte, seguimiento de la orden, tu portal, nueva solicitud, portal, portales, portal del cliente, pagina de soporte, abrir solicitud, consultar estado, folio, cliente abre ticket, formulario publico, sin iniciar sesion, enlace del portal, url del portal, slug, canal destino, acuse, plantilla whatsapp, plantilla de acuse, tipos publicos, texto de bienvenida, portal activo, desactivar portal, tu servicio, confirmar visita, calificar servicio, tus pagos, tus vencimientos, quien eres, portal de clientes]
pages: [client_portals, case_types, cases, case, help_center, contact, organization]
sources: [app/javascript/dashboard/views/gestorTickets/Portals.vue, app/javascript/dashboard/views/gestorTickets/PortalsHub.vue, app/javascript/dashboard/views/gestorTickets/ClientPortalSettings.vue, app/views/public/client_portals/*.erb, app/controllers/public/client_portals_controller.rb, app/controllers/public/case_portal_controller.rb, app/views/public/case_portal/*.erb, app/models/case_portal.rb]
reviewed: 2026-12-11
---
## Para qué sirve
Hay dos portales, cada uno con un trabajo:
- **Portal de servicio** (la puerta pública): una página de tu empresa donde cualquiera, sin usuario ni contraseña, abre una solicitud y recibe un folio, y después consulta en qué va. Cada solicitud llega como un caso de Soporte con su conversación.
- **Portal del cliente** (la «casa» de cada cliente): una sola liga por organización (o contacto) donde ve todo lo suyo: sus casos y órdenes (con su etapa, visita y reporte), sus cotizaciones, las tareas que le tocan, sus equipos (para anotar km u horas), sus pagos y vencimientos (despachos contables) y, si lo permites, abre solicitudes nuevas. Al final puede ligar a tu Centro de ayuda.

Los dos portales vienen para todas las cuentas (son de base).

Además hay **ligas sueltas** a una sola cosa: el seguimiento de una orden (la que va en los avisos, como «Voy en camino»), una cotización y un reporte. Si ya le compartiste su Portal del cliente, esas páginas muestran «← Tu portal», y desde su portal cada orden tiene «Ver detalle».

## Dónde está
- Ajustes › Portales: pestaña «Portal de servicio» (crear y administrar las páginas públicas) y pestaña «Portal del cliente» (qué ve el cliente en su portal).
- La liga del Portal del cliente de cada cliente se crea y comparte desde su organización, su contacto (botón «Portal del cliente» arriba, junto a «Editar») o el caso (arriba de las tareas del caso, y en la orden en «Ligas para el cliente»).
- Los tipos de caso que se ofrecen (en el Portal de servicio y en «Nueva solicitud» del Portal del cliente) se marcan en Catálogos › Casos y servicio › Tipos de caso con «Visible en el portal del cliente» (solo los de Soporte).
- En el portal del cliente, «Mis documentos»: lo que nos mandó y lo que le compartimos, y «Subir documento» (documentos o imágenes de hasta 10 MB que van al Google Drive de tu empresa; sale solo si el Administrador lo conectó). Ver [[expediente_cliente]].

## Cómo se hace
### Crear un portal
1. Entra a Ajustes › Portales, pestaña «Portal de servicio», y pulsa «+ Nuevo portal».
2. Escribe el «Nombre» y, si quieres, el «Slug (URL)»: la dirección queda como /portal/slug. Si lo dejas vacío, se genera del nombre.
3. Elige el «Idioma» (es o en) y el «Canal destino»: dónde nacen las conversaciones y por dónde sale el acuse con el folio. Solo salen bandejas de API, Email o WhatsApp. Si dejas «Predeterminado (API · creado automáticamente)», se usa uno de tipo API que se crea solo.
4. Si el canal es WhatsApp, en «Plantilla de acuse (WhatsApp)» escribe el «Nombre de la plantilla aprobada» y el «Idioma de la plantilla»; el folio va como primer dato ({{1}}) de la plantilla.
5. Escribe un «Texto de bienvenida» (opcional), deja marcado «Portal activo» y pulsa «Crear».
6. En la lista, copia la URL con el botón de copiar y compártela con tus clientes (en tu sitio, correo o redes).

### Administrar los portales
1. La lista muestra Portal, URL (clic para abrirlo), Destino, Tipos (cuántos tipos públicos) y Estado.
2. Pulsa «Activo» o «Inactivo» en la columna Estado para prender o apagar el portal.
3. El lápiz lo edita («Guardar») y el bote de basura lo elimina.

### Elegir qué puede pedir el cliente
1. Entra a Catálogos › Casos y servicio › Tipos de caso.
2. Edita cada tipo de Soporte que quieras ofrecer y marca «Visible en el portal del cliente».
3. Si ningún tipo está marcado, el portal te avisa que el formulario saldrá vacío; usa «Configurar tipos».

### Configurar el Portal del cliente
1. Entra a Ajustes › Portales, pestaña «Portal del cliente».
2. Arriba dice lo que «Siempre ve»: sus casos y órdenes (etapa, visita y reporte), las tareas que le tocan («Lo que necesitamos de ti»: las del caso con «¿Quién la hace?: El cliente», que trabaja desde su portal) y «Lo que estamos haciendo» (las tareas con «Nosotros, visible al cliente»; las internas nunca las ve). Abajo, en «Además, si lo activas», elige qué más ve: «Sus cotizaciones» (abiertas y de los últimos 30 días, para aceptarlas o rechazarlas), «Sus equipos con medidor» (para anotar km u horas) y «Abrir solicitudes nuevas» (con los tipos públicos).
3. Elige el «Centro de ayuda que se liga al final» (o «Ninguno») y pulsa «Guardar».
4. Para dárselo a un cliente, en su organización, su contacto o el caso crea o copia su liga del portal.

## Qué ve el cliente en su Portal del cliente
- Arriba, el nombre de su organización y «Hola, …». Si la liga es de una organización con varios contactos, primero elige quién es («¿Quién eres?»), para que quede registrado quién avanza cada tarea; «Cambiar» lo cambia.
- «Lo que necesitamos de ti»: sus tareas pendientes (incluidos los documentos que le pides cada mes).
- «Tus casos y proyectos»: cada caso con su etapa; las órdenes con «Ver detalle»; los proyectos con su avance (%), fases, hitos y casos del proyecto; y lo que ya hizo y «Lo que estamos haciendo».
- Si lo activaste: sus cotizaciones, sus equipos con medidor y «Abrir solicitudes nuevas».
- Con el módulo Despacho contable: «Tus pagos» (lo que tiene que pagar, con «Ya pagué» y su comprobante) y «Tus vencimientos» (e.firma, CSD…).

## Qué ve el cliente en el Portal de servicio
- La página de inicio dice «¿En qué podemos ayudarte?» con dos opciones: «Abrir una solicitud» y «Consultar estado».
- Abrir una solicitud: escribe su «Nombre», su «Correo electrónico» o «WhatsApp / teléfono» (al menos uno), el «Tipo de solicitud», la «Información adicional» del tipo (sus campos personalizados), «Asunto», «Mensaje» y «Adjuntos», y pulsa «Enviar solicitud». Ve «¡Solicitud registrada!» con su folio y le llega el acuse por el canal del portal.
- Consultar estado: escribe su correo o WhatsApp y el folio y pulsa «Consultar». Ve el estado, el tipo, la prioridad, la fecha de alta y el «Avance del ticket». Nunca ve notas internas ni datos del SLA. Para responder, usa el mismo canal por el que abrió el ticket.

## Dudas frecuentes
- ¿Quién atiende lo que llega por el portal? Las reglas de automatización (Ajustes › Casos y etapas › Reglas de automatización) deciden el responsable; el origen del caso es Web.
- ¿Se puede consultar una oportunidad desde el portal? No, solo casos de Soporte. Aunque marques un tipo de otra clase como visible, no sale en el portal.
- «No encontramos un ticket con esos datos»: el correo o WhatsApp no es el del contacto del caso, o el folio está mal.
- Para pausar un portal, pulsa su Estado o edítalo y quita «Portal activo». Un portal inactivo no se abre. Si lo eliminas, los clientes ya no podrán entrar a esa página.
- Cada orden de trabajo tiene su liga de seguimiento en «Ligas para el cliente» (Reporte de servicio): ahí el cliente ve en qué va, confirma la visita o pide otra fecha, ve el reporte y sus cotizaciones y, al terminar, califica de 1 a 5 estrellas. Va en los avisos (como «Voy en camino»). En esa misma tarjeta está la liga de su Portal del cliente.
- El Centro de ayuda (Agentes IA › Centro de ayuda) es otra cosa: artículos para que el cliente resuelva solo. Se puede ligar al final del Portal del cliente.

## Quién puede
Solo el Administrador ve Ajustes › Portales, crea, edita y elimina portales de servicio, configura el Portal del cliente y marca los tipos visibles. La liga del Portal del cliente de cada cliente la puede compartir quien ve su organización, contacto o caso. El cliente no necesita usuario.
