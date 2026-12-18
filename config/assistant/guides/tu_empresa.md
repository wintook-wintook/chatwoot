---
key: tu_empresa
title: Tu empresa (módulos y capacidades)
areas: [settings]
keywords: [formato de los mensajes, emojis, firma, separacion, negritas, indicaciones del formato, armarlo con dali, modulos, modulo, venta de unidades, inventario de unidades, prender modulo, apagar modulo, tu empresa, a que se dedica, sector, giro, giro de mi empresa, tipo de negocio, capacidades, proyectos, prender, apagar, activar, desactivar, ocultar del menu, servicio tecnico, servicios profesionales, despacho contable, venta en ruta, taller, servicio en campo, contratos, renovaciones, no encuentro mi negocio, general, datos, marca, logo, idioma, nombre de la empresa, uso interno, asistente dali, licencia, codigo kya, viaticos, almacenamiento, espacio, espacio usado, limite de almacenamiento, sin espacio, google drive, conectar drive, desconectar drive, borrar adjuntos viejos, adjuntos viejos, tamano maximo de archivo]
pages: [business_profile, business_modules, account_settings, company_voice, follow_up_presets]
sources: [app/javascript/dashboard/routes/dashboard/settings/businessProfile/BusinessProfile.vue, config/kontrolya/capabilities.yml, config/kontrolya/modules.yml, app/controllers/api/v1/accounts/business_profiles_controller.rb, app/javascript/dashboard/routes/dashboard/settings/account/*.vue, app/services/kontrolya/modules.rb, app/services/accounts/storage_usage.rb, app/services/accounts/attachment_retention.rb, app/controllers/api/v1/accounts/drive_connections_controller.rb]
reviewed: 2026-12-17
---
## Para qué sirve
- Prender los módulos que usa tu empresa (taller, venta en ruta y reparto, despacho contable, venta de unidades, encuestas, agenda avanzada) y ocultar lo que no usas.
- Ahí también está «Cómo habla tu empresa» (datos del negocio y voz de los agentes). Su «Tono» es un combo (Cercano y amable de tú, Formal y respetuoso de usted, Directo y práctico de tú) y debajo va el «Detalle del estilo» libre. Todos los agentes listos parten de ese tono («Igual que la empresa»).
- «Formato de los mensajes» (en la misma pestaña, debajo de la voz): cómo se ven los mensajes de todos los agentes listos y del Seguimiento IA. Combos «Emojis» (uno como máximo, ninguno o libres), «Firma» (en el primer mensaje y al despedirse, en todos o nunca), «Separación» (un renglón en blanco entre ideas o todo junto) y «Negritas» (solo el dato clave o nunca), más «Indicaciones del formato» con tus palabras. «Armarlo con Dali» lee lo que escribiste, acomoda solo los combos de los que hablaste y te sugiere arreglos concretos de las bienvenidas de tus agentes; luego «Guardar». Si no lo llenas, va lo recomendado (lo primero de cada combo). Antes de mandar, el agente acomoda el mensaje solo: sin dobles espacios ni espacio antes del signo, párrafos cortos con la pregunta aparte en los mensajes largos, 3 o más opciones una por renglón con «•», y por canal: en WhatsApp negritas con *un asterisco* y ligas tal cual; en Facebook, Instagram y SMS sin marcas. «Probar» ya sale con ese formato. No aplica a los Agentes a medida. Las «Indicaciones adicionales» de cada agente son otra cosa: reglas de su negocio. Debajo está «Plática guiada» (prendida): memoria de la plática, etapas, aceptar si no tiene un dato y entender qué pide; apágala solo si algo no funciona.
- «Almacenamiento y archivos»: cuánto guarda tu empresa en Kontrolya, el Google Drive de la empresa (donde va lo que se sube al expediente) y si se borran los adjuntos viejos de las conversaciones.
- Y lo que antes era «Configuración de cuenta»: el nombre, el idioma, el dominio y correo de soporte, cuándo se resuelven solas las conversaciones, el ID de la cuenta, el logo y color de la marca, y el nombre del asistente.
- Es del Administrador.

## Dónde está
- Ajustes › «Tu empresa» ([[business_profile]]), con pestañas: «General» (la primera; arriba «Cuenta»: nombre de la empresa, idioma, dominio, correo de soporte, «resolver automáticamente» después de N días, con su botón Guardar arriba a la derecha; luego «Logo y colores», que se guarda al momento; «Almacenamiento y archivos»; y al final el ID de la cuenta y la versión), «Módulos» ([[business_modules]]), «Cómo habla tu empresa», «Uso interno» y «Asistente Dali» (el nombre del asistente y los modelos de IA que usa cada parte).
- Ya no hay «A qué se dedica» ni «Capacidades»: lo que se ve lo decide el Administrador prendiendo o apagando módulos.
- «Configuración de cuenta» ya no sale en el menú: su liga lleva a «General».
- Las plantillas de seguimiento están en Catálogos › «Plantillas de seguimiento» ([[follow_up_presets]]).
- «Cómo habla tu empresa» también sigue en Agentes IA ([[company_voice]]).

## Cómo se hace
### Prender o apagar un módulo
1. Ajustes › Tu empresa › «Módulos» (solo el Administrador de la cuenta).
2. Lo de base (cotizaciones, agenda, cobranza, contratos y lo incluido en la póliza, renovaciones, proyectos, visitas de los técnicos, mantenimientos, horas cobrables, clientes, campañas, Dali…) ya viene para todos y no se apaga. Los módulos son paquetes para ciertos giros y salen en este orden: «Agentes de IA» (Agentes listos, agentes a medida, Seguimiento IA con «Delegar seguimiento» en conversaciones, casos y contactos ([[seguimiento_ia]]), las campañas por WhatsApp (por correo no lo necesitan) y «Cómo habla tu empresa», [[agentes_listos]]; Dali y la IA de apoyo van incluidos sin él; las cuentas de antes lo tienen prendido y las nuevas nacen sin él), «Tablero de control» (indicadores con meta y semáforo que arma Dali, [[tablero_control]]), «Agenda avanzada» (horario por persona, reglas, cabinas, página pública de reservas, anticipo y lista de espera, [[agenda_citas]]), «Encuestas» (satisfacción, NPS y entrevistas conectadas a casos, visitas, eventos, contratos y campañas, [[encuestas]]), «Venta de unidades» (autos, lotes, casas o maquinaria que se venden una sola vez, [[venta_de_unidades]]), «Taller», «Venta en ruta y reparto» y «Despacho contable». Los tipos de cita sencillos son de base, en Catálogos › Ventas › «Tipos de cita» ([[appointment_types]]).
3. Cada módulo dice para quién es y qué incluye. En una cuenta nueva vienen apagados: marca la casilla «Prendido» de los que usas y sus opciones aparecen en el menú para todo el equipo. Al prender «Taller» también queda activo; si falta definir qué equipos recibes, ahí mismo sale el aviso con la liga a [[equipment_types]].
4. Desmarca la casilla «Prendido» para apagar uno: se oculta todo lo que trae a todo el equipo, pero no se borra nada; al prenderlo otra vez todo sigue ahí. No se apagan partes sueltas de un módulo: si un cliente lo necesita, lo hace Kontrolya.

### Uso interno (las organizaciones que son tu empresa)
1. Ajustes › Tu empresa › «Uso interno». Busca la organización (tu empresa, una sucursal o un área; primero dala de alta en Clientes › Organizaciones) y elígela; con la ✕ la quitas.
2. Desde ese momento, en Clientes se ve con la etiqueta «Uso interno» y:
   - no cuenta en ventas, Mi negocio, cobranza, rentabilidad ni calificaciones;
   - a sus contactos (tus empleados) no les llegan campañas, no entran al embudo y los agentes listos no los atienden como prospectos o clientes;
   - con el módulo Taller prendido, sus equipos se atienden en el taller sin avisos al cliente, sin encuesta, y con lo gastado por equipo.

### Almacenamiento y archivos
1. Ajustes › Tu empresa › «General» › «Almacenamiento y archivos» (solo el Administrador).
2. «Espacio usado»: lo que tu empresa guarda en Kontrolya contra su límite (5 GB si Kontrolya no te dio otro). Cuenta lo que llega y se manda por conversaciones, las evidencias de campo (bitácora, reportes) y los comprobantes; cada archivo una vez. Lo que está en tu Google Drive no cuenta. Se mide cada noche.
3. Al 80 % al Administrador le sale un aviso arriba en todas las pantallas; al 100 % se pone rojo y ya no se pueden mandar archivos en conversaciones ni subir evidencias. Lo que mandan tus clientes sí sigue llegando.
4. «Conectar Google Drive»: entras con la cuenta de Google de la empresa (mejor una unidad compartida, no la de una persona) y das permiso. Desde ahí lo que tu equipo sube en la pestaña «Archivos» y lo que tus clientes suben en «Mis documentos» se guarda en tu Drive, en Kontrolya / cliente / caso ([[expediente_cliente]]). Kontrolya solo ve lo que crea o lo que alguien elige. «Desconectar» no borra nada de tu Drive.
5. «Borrar adjuntos viejos de las conversaciones»: Nunca (así viene), después de 6, 12 o 24 meses. Cada noche se borran los archivos de mensajes más viejos que eso; el mensaje se queda con «Archivo vencido». Libera espacio.

## Reglas y límites
- Tamaño máximo por archivo: conversaciones 16 MB (Kontrolya puede darle más a tu cuenta, hasta 100 MB; aun así WhatsApp, el correo y el SMS aceptan lo suyo: ver [[conversaciones]]); expediente y portal 10 MB; evidencias de campo 10 MB. Solo documentos (PDF, Word, Excel, PowerPoint, CSV, texto), imágenes, y en conversaciones también audio y video. No entran programas (.exe, .apk…), comprimidos (.zip, .rar), páginas (.html), .svg ni archivos con macros (.docm, .xlsm); y se revisa el contenido: un programa con nombre .pdf se rechaza.
- Si un cliente manda por WhatsApp o correo un archivo de esos o de más del tope de tu cuenta (16 MB si no te dieron más), su mensaje sí entra pero el archivo no se guarda: en su lugar dice «Archivo no guardado por seguridad» o «Archivo muy grande».
- Apagar solo oculta: no se borra ningún dato. Al prenderlo otra vez todo sigue ahí.
- Las cuentas de antes se quedaron con lo que tenían prendido (los módulos que ya usaban, prendidos, y las partes que habían apagado, apagadas).
- Una cuenta nueva trae todos los módulos apagados (lo de base sí viene completo); el Administrador prende los que usa. Revisarlos es un paso de Mi capacitación › Configura tu cuenta.

## Preguntas frecuentes
- Me preguntan por el taller, la venta en ruta, el control de viáticos o las obligaciones del despacho y no lo veo: es un módulo y alguien lo apagó (el control de viáticos viene con «Venta en ruta y reparto»; los documentos del mes del cliente, con «Despacho contable»; el inventario de autos, lotes o casas, con «Venta de unidades»; las encuestas, con «Encuestas»; la página de reservas y los horarios del equipo, con «Agenda avanzada»; los agentes, con «Agentes de IA»: sin él, al abrir Agentes IA sale «El módulo «Agentes de IA» no está activo»). El Administrador lo prende en Ajustes › Tu empresa › «Módulos».
- ¿Por qué ya no veo «Equipos»? Revisa en Módulos que «Taller» esté prendido. Las visitas de los técnicos («Agendar visitas»), los mantenimientos programados y el portal de servicio son de base: siempre están. Si están prendidos y aún no lo ves, pídeselo a Kontrolya: alguna parte está apagada para tu cuenta.
- ¿Dónde elijo a qué se dedica mi empresa? Ya no se elige: prende en «Módulos» lo que usas, o arma tu cuenta platicando con Dali en Inicio › «Construye tu Kontrolya con Dali» ([[crm_builder]], solo el Administrador).
- Entré por una liga y dice «Esta parte está apagada»: su módulo está apagado. El Administrador lo prende en Ajustes › Tu empresa › Módulos; nada se borró.
- ¿Por qué no puedo apagar Cobranza o Contratos? Son de base: van siempre.
- ¿Dónde quedó «Pagos de clientes»? En Ventas, junto a Cobranza.
- ¿Dónde cambio el nombre, el idioma o el logo de la cuenta? En la pestaña «General»: arriba «Cuenta» (guarda con «Actualizar configuración») y abajo «Logo y colores» (se guarda al momento). Detalle en la guía ajustes_catalogos.
- ¿Dónde quedaron «Datos» y «Marca»? Juntas en la pestaña «General»; las ligas viejas llevan ahí.
- ¿Me piden un código o una licencia para un módulo? Por ahora no: las licencias están apagadas y todos los módulos se pueden prender y apagar desde «Módulos».
