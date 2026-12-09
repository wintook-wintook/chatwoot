---
key: ajustes_catalogos
title: Ajustes y catálogos
areas: [settings]
keywords: [ajustes, demostraciones, demo, armar una demo, kit de demo, importar demo, exportar demo, limpiar demo, configuracion, configuracion de cuenta, nombre de la cuenta, idioma, idioma del sitio, id de la cuenta, logo, marca, color de la empresa, nombre del asistente, modelo de openai, modelos de ia, que modelo usa, resolver automaticamente, facturacion, plan, licencias, catalogo, catalogos, etiquetas, crear etiqueta, atributos personalizados, campo extra, respuestas predefinidas, plantillas de whatsapp, productos y servicios, motivos de cierre, ganada, perdida, pospuesta, cancelada, resultados de tareas, tiempo dedicado, motivos de cancelacion, embudos de contactos, tipos de caso, clasificaciones, politicas sla, tipos de contrato, datos propios, puntaje de tareas, pesos, restaurar de fabrica, casos y etapas, folio, reglas de uso, configurar reglas, opciones ocultas, ctrl shift h, portales, formatos de cotizacion, otros, datos generales, catalogos para organizacion, catalogos para productos y servicios, condiciones de venta, plantillas de seguimiento, rutas y flotilla, taller tipos equipo, tipos de obligacion, configuracion de cuenta, tu empresa]
pages: [settings, business_profile, demo_kits, catalog, product_catalogs, account_settings, users, roles, teams, inboxes, integrations, billing, case_types, close_reasons, task_outcomes, labels, custom_attributes, canned_responses, whatsapp_templates, contact_funnels, contract_types, sla_policies, classifications, case_rules, task_scoring, usage_rules, my_summary_rules, sales_conditions, organization_catalogs, client_portals, quote_formats, follow_up_presets, equipment_types, obligation_types, route_fleet]
sources: [app/javascript/dashboard/components/layout/config/sidebarItems/v2/index.js, app/javascript/dashboard/routes/dashboard/settings/account/*.vue, app/javascript/dashboard/components/layout/config/sidebarItems/gestorTickets.js, app/javascript/dashboard/i18n/locale/es/settings.json, app/javascript/dashboard/routes/dashboard/settings/demoKits/*.vue, app/javascript/dashboard/routes/dashboard/settings/billing/**/*.vue, app/javascript/dashboard/routes/dashboard/settings/labels/*.vue, app/javascript/dashboard/routes/dashboard/settings/attributes/*.vue, app/javascript/dashboard/views/gestorTickets/OutcomeReasonsConfig.vue, app/javascript/dashboard/views/gestorTickets/commercial/OutcomeReasons.vue, app/javascript/dashboard/views/gestorTickets/TaskOutcomesConfig.vue, app/javascript/dashboard/views/gestorTickets/TaskPriorityConfig.vue, app/javascript/dashboard/views/contracts/ContractTypes.vue, app/javascript/dashboard/i18n/locale/es/generalSettings.json, app/javascript/dashboard/i18n/locale/es/labelsMgmt.json, app/javascript/dashboard/i18n/locale/es/attributesMgmt.json]
reviewed: 2026-12-09
---
## Para qué sirve
- Ajustes: la configuración de la cuenta y quién entra y cómo trabaja. Es del Administrador.
- Catálogos: las listas que se dan de alta una vez y se usan en todo el sistema para clasificar o llenar datos.

## Dónde está
### Ajustes
El menú de Ajustes ([[settings]]), en orden: «Tu empresa», «Usuarios», «Roles», «Equipos», «Bandejas de Entrada», «Embudos de contactos», «Integraciones», «Facturación» (solo en la nube), «Portales», «Formatos de cotización» y «Casos y etapas».
- «Tu empresa» ([[business_profile]]): el nombre, idioma, dominio, correo de soporte, «ID de la cuenta», el logo y los colores (pestaña «General»), los módulos, cómo habla tu empresa, uso interno y el «Asistente Dali». Detalle en la guía [[tu_empresa]]. «Configuración de Cuenta» ya no sale en el menú: su liga lleva a Tu empresa › «General».
- «Usuarios» y «Roles»: quién entra y qué ve cada rol. Detalle en la guía [[usuarios_roles]] ([[users]], [[roles]]).
- «Equipos», «Bandejas de Entrada» e «Integraciones»: los canales, quién los atiende y las conexiones con otras herramientas. Detalle en la guía [[bandejas_integraciones]] ([[inboxes]], [[integrations]]).
- «Facturación»: tu plan y licencias (solo en la versión en la nube).
- «Embudos de contactos»: cómo se acomodan las conversaciones en su tablero (guía [[embudo_contactos]]; [[contact_funnels]]).
- «Portales»: la página pública donde el cliente abre solicitudes («Portal de servicio») y la liga de cada cliente («Portal del cliente»). Detalle en la guía [[portales_cliente]] ([[client_portals]]).
- «Reglas de uso» ya no sale en el menú de Ajustes: el Administrador la abre desde Inicio › Mi resumen › pestaña «Cómo voy» › «Configurar reglas». Ahí están «Reglas a auditar» (guía [[reglas_de_uso]]) y «Puntaje de tareas» (cómo se ordena «Mi día»).
- «Formatos de cotización»: cómo se ven la cotización que abre el cliente y su PDF (bloques, logo, datos de tu empresa, datos bancarios); puedes tener varios y elegir uno por omisión. Detalle en la guía [[cotizaciones]] ([[quote_formats]]).
- «Demostraciones» ya no sale en el menú: es una opción oculta que se abre con Ctrl+Shift+H (solo administradores; ver abajo).
- «Casos y etapas» (se despliega): Reglas de automatización, Inteligencia Artificial, Parámetros de ventas, Resumen del negocio: acceso, Ajustes del módulo y Configuración de folio. Las reglas se explican en la guía [[reglas_automatizacion_casos]] ([[case_rules]]).
- «Construye tu Kontrolya con Dali» ya no sale en Ajustes: está en Inicio, debajo de Mi capacitación (solo el Administrador; [[crm_builder]]).

### Catálogos
El menú de Catálogos empieza con «Productos y servicios» y «Respuestas Predefinidas», sueltos arriba, y sigue con cuatro grupos que se abren y se cierran: «Ventas», «Casos y servicio», «Comunicación» y «Otros» (antes «Datos generales»). Al entrar a Catálogos el grupo «Ventas» sale abierto y al entrar a una lista se abre su grupo; abrir un grupo no cierra los demás. Cada quien ve solo las listas que su permiso y las capacidades de la cuenta dejan abrir, y un grupo sin ninguna no sale.
- Arriba, sueltos: «Productos y servicios» (lo que vendes, con precio; guía [[catalogo_productos]], [[catalog]]) y debajo «Respuestas Predefinidas» (los textos listos para contestar; guía [[respuestas_plantillas]], [[canned_responses]]).
- Ventas:
  - «Catálogos para organización»: las listas de la organización (tipo de cliente, calificación, giro, origen, zona, cobrador), las monedas y las ubicaciones.
  - «Catálogos para productos y servicios»: categorías, unidades de medida, impuestos, retenciones, listas de precios y monedas del producto (a la izquierda la lista, a la derecha el elegido).
  - «Condiciones de venta»: las condiciones de pago (con parcialidades) y las condiciones generales de las cotizaciones. Detalle en la guía [[condiciones_venta]].
  - «Tipos de contrato»: los servicios recurrentes que se contratan. Detalle en la guía [[contratos]] ([[contract_types]]).
  - «Rutas y flotilla» (solo con Venta en ruta): rutas, camiones y choferes ([[route_fleet]]).
  - «Tipos de cita»: cómo se agenda cada cita (duración, modalidad, quién atiende, reglas y, con Agenda avanzada, la página de reservas). Detalle en la guía [[agenda_citas]] ([[appointment_types]]).
- Casos y servicio:
  - «Tipos de caso», «Clasificaciones» y «Políticas SLA»: cómo se arman los casos, sus campos, sus etapas y los tiempos de atención. Detalle en la guía [[tipos_caso]] ([[case_types]]).
  - «Motivos de cierre»: por qué se gana, se pierde, se pospone o se cancela una oportunidad o un caso.
  - «Resultados de tareas»: las opciones del reporte de cierre de una tarea, si el tiempo dedicado es obligatorio y los «Motivos de cancelación».
  - «Taller tipos equipo» (solo con el módulo Taller), «Tipos de obligación» (solo con el módulo Despacho contable) y «Tipos de unidad» (solo con el módulo Inventario de unidades; antes estaba en Ventas; guía [[venta_de_unidades]], [[unit_types]]).
- Comunicación:
  - «Plantillas de WhatsApp»: las plantillas aprobadas para escribir por WhatsApp. Detalle en la guía [[respuestas_plantillas]] ([[whatsapp_templates]]).
  - «Plantillas de seguimiento»: las recetas del Seguimiento IA ([[follow_up_presets]]).
  - «Encuestas» (solo con el módulo Encuestas): las encuestas y cuándo se mandan. Detalle en la guía [[encuestas]] ([[surveys_catalog]]).
- Otros:
  - «Etiquetas» ([[labels]]) y «Atributos Personalizados» ([[custom_attributes]]): para clasificar conversaciones y contactos, y los campos extra que quieras guardar.


## Cómo se hace
### Cambiar el nombre o el idioma de la cuenta
1. Entra a Ajustes › Tu empresa, pestaña «General» ([[account_settings]]).
2. En «Cuenta» cambia el «Nombre de la cuenta» o el «Idioma del sitio».
3. Si tu cuenta lo tiene, también ahí están el dominio, el correo de soporte y cuántos días sin actividad para resolver sola una conversación (de 1 a 999).
4. Pulsa «Actualizar configuración» (arriba a la derecha). Ese botón guarda solo «Cuenta».
Al final de «General», «ID de la cuenta» muestra el número de tu cuenta, que se usa para conectar otro sistema por la API, y la versión de la plataforma.

### Poner el logo y el color de la empresa
1. En Ajustes › Tu empresa › «General», baja a «Logo y colores».
2. «Subir logo» (o «Cambiar logo»): PNG, JPG, SVG o WebP de hasta 2 MB, mejor cuadrado. «Quitar logo» lo borra.
3. En «Color de la empresa» elige: «Predeterminado», «Cálido», «Bosque», «Índigo», «Sepia», «Alto contraste», «Violeta», «Turquesa», «Rosa» o «Grafito».
Se guarda al momento. El logo sale arriba del menú y el color es el de todo el equipo; cada quien puede elegir otro en su perfil (guía mi_perfil).

### Cambiar el nombre del asistente y ver qué modelos de IA se usan
1. Entra a Ajustes › Tu empresa.
2. Abre la pestaña «Asistente Dali».
3. Escribe el «Nombre del asistente» (hasta 30 letras) o déjalo vacío para que se llame Dali.
4. Pulsa «Guardar» de ese apartado.
5. Abajo está la tabla «Modelos de IA de la plataforma»: qué modelo de OpenAI usa cada parte (Dali, Dali para cifras, agentes que atienden clientes, revisar y entrenar, escoger respuestas predefinidas, hojas de Google, agentes 1.0 y otras funciones). Es solo informativa: los modelos son los mismos para todas las cuentas y Kontrolya los cambia con una actualización cuando conviene; ya no se eligen por cuenta.

### Dar de alta motivos de cierre
1. Entra a Catálogos › Motivos de cierre. Hay cuatro grupos: «Ganada», «Perdida», «Pospuesta» y «Cancelada».
2. En el grupo, escribe en «Nuevo motivo» y pulsa «Agregar».
3. Para cambiar un motivo, edita su texto (se guarda al salir del cuadro). Desmarca «Activo» para dejar de usarlo; es mejor que borrarlo, porque conserva la historia.
Si un resultado tiene motivos activos, al marcar la oportunidad hay que elegir uno. Solo sale si la clase Ventas está activa en tu cuenta.

### Dar de alta resultados y motivos de cancelación de tareas
1. Entra a Catálogos › Resultados de tareas.
2. «Exigir el tiempo dedicado en los reportes» (viene marcado): al concluir una tarea o reportar una actividad hay que decir cuánto tomó. Se guarda al marcarlo.
3. En la lista de resultados escribe en «Nuevo resultado» y pulsa «Agregar». Vienen: Logrado, No contestó, Reprogramar, No se pudo.
4. En «Motivos de cancelación» escribe en «Nuevo motivo…» y pulsa «Agregar». Se piden al cancelar una tarea o tarea agendada; el motivo «Otro» pide escribir el motivo.
5. Edita el texto de cualquiera (se guarda al salir del cuadro) o desmarca «Activo».

### Crear una etiqueta
1. Entra a Catálogos › Etiquetas y pulsa «Agregar etiqueta».
2. Escribe el «Nombre de la etiqueta» (mínimo 2 letras, sin espacios; se guarda en minúsculas), una «Descripción» si quieres y el «Color».
3. Deja «Mostrar etiqueta en la barra lateral» si quieres verla en el menú.
4. Pulsa «Crear». Para cambiarla usa «Editar»; para quitarla, «Eliminar».

### Crear un atributo personalizado
1. Entra a Catálogos › Atributos Personalizados. Las pestañas «Conversación» y «Contacto» separan los de cada uno.
2. Pulsa «Agregar Atributo Personalizado».
3. En «Se Aplica a» elige conversación o contacto. Escribe el «Nombre para Mostrar» (la «Clave» se llena sola, sin espacios) y la «Descripción» (obligatoria).
4. Elige el «Tipo»: texto, número, liga, fecha, lista o casilla. En lista escribe los «Valores de la Lista» (Enter después de cada uno). En texto puedes «Habilitar validación regex».
5. Pulsa «Crear». Al editarlo ya no se cambian la clave ni el tipo. Para borrarlo, «Eliminar» y escribe su nombre para confirmar.

### Dar de alta un tipo de contrato
1. Entra a Catálogos › Tipos de contrato y pulsa «Nuevo tipo».
2. Escribe el «Nombre», el «Color», «Se cobra cada» (número y «días», «semanas», «meses» o «años»), el «Plazo por omisión (meses)» (vacío = sin plazo) y si «Se renueva solo al terminar el plazo».
3. En «Datos propios» pulsa «Agregar dato» para lo que pide este tipo (texto, número o fecha); hasta 20.
4. Deja «Activo (se puede elegir en contratos nuevos)» y pulsa «Guardar». No se borran: se desactivan.

### Condiciones de pago con parcialidades y pronto pago
1. Entra a Catálogos › Condiciones de venta, pestaña «Condiciones de pago», y pulsa «Nueva condición» o el lápiz de una (más detalle en la guía [[condiciones_venta]]).
2. Además del nombre, puedes poner «Descuento por pronto pago (%)» y «Si paga dentro de (días)».
3. En «Parcialidades» pulsa «Agregar parcialidad» y escribe el % y a cuántos días (por ejemplo 50 % a 0 días y 50 % a 30 días). Deben sumar 100 %; sin parcialidades es un solo pago.
4. Pulsa «Guardar». En la lista se ven debajo del nombre.

### Listas de organizaciones, monedas y ubicaciones
1. Entra a Catálogos › Catálogos para organización (las cambia el Administrador; los demás solo las consultan).
2. A la izquierda eliges la lista: Tipo de cliente, Calificación, Giro, Origen, Zona, Cobrador, Monedas, Países o Estados (por país). Las ciudades se agregan al capturar un domicilio.
3. Agrega, edita, marca la predeterminada (se propone al crear una organización) o desactiva la que ya no uses (lo que ya se usa no se borra).

### Ajustar el puntaje de tareas
1. Entra a Inicio › Mi resumen › pestaña «Cómo voy» y pulsa «Configurar reglas» (solo el Administrador); abre la pestaña «Puntaje de tareas».
2. Cada situación suma puntos: vencimiento («Tarea vencida (base)», «Por cada día de atraso», «Vence hoy», «Vence mañana»…), prioridad, proyecto, soporte (SLA), orden de trabajo, oportunidad y otros («Caso en espera (cliente / tercero)» resta). Más puntos = más arriba en «Mi día».
3. Los ejemplos A y B de arriba muestran cuál quedaría primero con tus pesos.
4. Pulsa «Guardar». «Restaurar de fábrica» regresa los valores de fábrica (luego guarda). Valores permitidos: de -100 a 200.
5. «Avisar «Nueva urgente» desde este puntaje» decide desde cuántos puntos se avisa una tarea urgente nueva.

### Armar una demostración (opción oculta: Ctrl+Shift+H › Demostraciones)
1. En «Importar una demo» elige una demo que trae Kontrolya (por ejemplo «Estética Bella Luz»: agente de Atención a clientes, 16 servicios con precio y duración, chat de la página) o «Subir un archivo .json» que exportaste de otra cuenta.
2. Revisa qué va a crear y elige quién de tu cuenta va en cada lugar (quien atiende las citas o a quien el agente le pasa la plática; para agendar, alguien con Google conectado) y la bandeja (un chat de página nuevo o una que ya tengas).
3. «Crear la demo». Si ya existe un producto con la misma clave o un agente con el mismo nombre, se actualiza (no se duplica).
4. En «Demos importadas»: «Abrir el chat de la página» para probarla como cliente; al terminar, «Limpiar lo de la demo» borra las pláticas, cotizaciones, oportunidades y citas (también el evento de Google) que salieron en la demo y deja la configuración; «Quitar la demo» además borra lo que creó la importación (agentes, bandeja, productos nuevos).
5. Para llevarte una demo a otra cuenta o servidor: en «Exportar una demo» ponle nombre, marca los agentes y las categorías del catálogo y «Descargar .json». No lleva conversaciones, contactos, contraseñas, tokens de Google ni respuestas predefinidas; las personas van como lugares que se eligen al importar.

### Ver la facturación
Ajustes › Facturación muestra tu «Plan Actual» y licencias. «Ir al portal de facturación» abre tus facturas, datos de pago o la cancelación; «Chatea con nosotros» pide ayuda.

## Límites
- Borrar un motivo de cierre o un resultado de tarea pide confirmación («¿Borrar …?») y lo quita de donde se usaba; mejor desactívalo.
- Si borras todos los motivos o resultados de un grupo, vuelven los de fábrica.
- Renombrar «Otro» en motivos de cancelación hace que ya no pida escribir el motivo.

## Dudas frecuentes
- No veo Ajustes en el menú: solo lo ve el Administrador.
- En Catálogos veo menos listas que otra persona: cada quien ve las que su permiso deja abrir. La mayoría son del Administrador.
- ¿Dónde quedaron Automatización, Macros, Base de Conocimiento y Análisis de sitio? En el menú Agentes IA.
- ¿Dónde quedó Portales del cliente? Ahora está en Ajustes › Portales: la pestaña «Portal de servicio» es la página pública donde abren solicitudes y «Portal del cliente» configura la liga de cada cliente.
- ¿Cambio mi nombre o contraseña aquí? No, en tu perfil (guía mi_perfil).
- ¿Dónde quedó «Configuración de Cuenta»? En Ajustes › Tu empresa, pestaña «General» (y el nombre del asistente en la pestaña «Asistente Dali»).
- ¿Dónde quedaron «Reglas de uso» y «Puntaje de tareas»? Ya no van en el menú de Ajustes: se abren desde Inicio › Mi resumen › «Cómo voy» › «Configurar reglas».
- ¿Dónde quedó «Demostraciones»? Es una opción oculta: Ctrl+Shift+H (solo administradores).
- ¿Dónde quedaron «Tipos de cita» y «Tipos de unidad»? «Tipos de cita» está en Catálogos › Ventas y «Tipos de unidad» en Catálogos › Casos y servicio.

## Quién puede
Ajustes es solo del Administrador; ningún otro rol entra, aunque se le cambie el nivel. En Catálogos casi todo es del Administrador. Los demás pueden abrir, por ejemplo, Respuestas Predefinidas; Productos y servicios si su rol entra a Ventas o Servicio (para cambiarlo hace falta Ventas en «Todo»); y Tipos de contrato para consultar si entra a Clientes o Ventas (solo el Administrador los da de alta).
