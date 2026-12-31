# Dali explica fallas de terceros, correo, importaciones y Google · Plan

Versión 1.8 · 30/12/2026 · **Hechas todas las fases, menos las opcionales C3 y W3 y la medición con IA (§9), en `fix/dali_causas_reales`. T-D1 a T-D28 confirmadas.** La 1.1 agregó importaciones (Parte 3) y Google (Parte 4); la 1.2, los agentes IA y sus fuentes (Parte 5); la 1.3, lo que Meta puede decir de WhatsApp (Parte 6).

Soporte, y lo que hoy le reporta mal a Dali: la bandeja de correo, el importador de contactos, la sincronización de Docs y Hojas y la pantalla del calendario. **No cambia los motores de agentes IA.**

## 1. Qué se quiere

1. **Terceros.** Que Dali distinga si algo falló por la cuenta del cliente, por el proveedor (WhatsApp, OpenAI, Google…) o por nosotros.
2. **Correo.** Que ayude a conectar un canal de correo y, si no funciona, diga qué dato está mal y cómo corregirlo.

3. **Importaciones.** Cuántos contactos entraron, cuántos no y por qué.
4. **Google.** Por qué no se ve un calendario o no se lee un Doc o una Hoja: permiso, archivo, límite, caída de Google o falla nuestra.
5. **Agentes IA.** Si el agente contestó mal porque **su fuente falló**, no decir que «falta la información».

Tienen algo en común: Dali ya revisa casi todo esto, pero **a veces el sistema le reporta que salió bien cuando no fue así**. Primero se corrige eso.

## 2. Cómo está hoy (leído y probado el 30/12/2026)

### Terceros

| Ya hay | Falta |
|---|---|
| El motivo del proveedor en cada mensaje que no salió | Juntar los del mismo proveedor a la misma hora |
| Los errores de OpenAI y Google de los agentes, por empresa y con hora | Contar a cuántas empresas les pasó |
| Pregunta en vivo a varios canales | Saber que falló hace rato si ahora ya contesta |
| `Kontrolya::AiHealth`: OpenAI sin saldo o llave que no sirve | Lo pasajero (saturado, caído) no se resume en ningún lado |

La comparación entre empresas solo existe para los errores del panel («También les pasa a otras empresas»).

### Correo

**Lo que Dali ya puede:** revisar la lectura del buzón (usuario rechazado, sin conexión, SSL, desde cuándo falla), avisar si la bandeja se
desconectó, contar los correos que no salieron y hacer una prueba de ida y vuelta.

**Lo que no puede:** decir qué servidor y puerto van según el correo de la persona, revisar los datos de envío (SMTP) ni traducir sus errores:
el catálogo `error_catalog.yml` no tiene ninguno de correo.

### Tres fallas encontradas

| | Falla | Cómo se comprobó |
|---|---|---|
| **A** | Si los datos del correo son rechazados, la pantalla dice que no se guardó, **pero sí se guardan** y se quita el aviso de desconexión | Prueba con SMTP rechazado: respondió 422 y `smtp_enabled` y el servidor malo quedaron guardados. `inboxes_controller.rb#update_channel`: el `return` solo sale del método que valida. Viene del proyecto original, que también lo tiene en 4.19 |
| **B** | Si el servidor no tiene correo propio del sistema (`SMTP_ADDRESS`), la respuesta por correo no sale **y queda como enviada**, aunque la bandeja tenga su propio SMTP | Prueba sin esa variable: `sent`, sin error. Con ella: `failed` con su motivo. No ocurre en modo desarrollo; hay que revisar si el servidor de producción la tiene |
| **C** | La pantalla de SMTP dice siempre «No se pudieron guardar los ajustes SMTP», sin el motivo | `SmtpSettings.vue`: ignora el mensaje que sí manda el servidor. La de IMAP sí lo muestra |

## 3. Parte 1 · Correo

```
 ¿qué correo es? ──► proveedor ──► datos que van ──► la persona los captura ──► prueba ──► funciona
 ventas@empresa.com   (Google,     (servidor,         en la pantalla               │
                      Microsoft,    puerto,           (nunca en el chat)           └──► qué falló y qué cambiar
                      hosting)      seguridad)
```

### C0 · Corregir las tres fallas
- **A:** si la validación falla, no se guarda nada y la bandeja queda como estaba.
- **B:** con SMTP propio (o Google/Microsoft conectado), la respuesta sale aunque el sistema no tenga el suyo. Si de verdad no hay con qué enviar, queda como fallida y con motivo.
- **C:** la pantalla dice el motivo en palabras sencillas.
- Sin esto, Dali daría consejos sobre datos que la pantalla dice que no guardó.

**Avance C0 (30/12/2026): hecha.**

- Los datos se prueban antes de guardar; si fallan, no cambia nada.
- La respuesta sale por el SMTP de la bandeja, o por su Google o Microsoft, aunque el sistema no tenga el suyo. Sin nada con qué enviar, queda como fallida y con motivo.
- Corregido también: si el servidor rechazaba la dirección (501), el mensaje quedaba como enviado.
- La pantalla de SMTP dice el motivo: contraseña, servidor, puerto o seguridad.
- **Cómo se probó:** simulado; sin un servidor de correo real.

### C1 · Dali entiende los errores de correo
- Errores de envío en el catálogo: contraseña rechazada, servidor que no existe, puerto cerrado, seguridad equivocada, remitente no permitido, tope de envíos, destinatario inexistente.
- Revisa los datos sin leer la contraseña: IMAP encendido y SMTP apagado (recibe y no envía), puerto que no va con la seguridad, usuario distinto al correo.
- Corregir el consejo de Outlook: hoy recomienda una contraseña de aplicación. Microsoft ha ido retirando ese acceso; **se confirma en su documentación antes de escribir el texto**.

**Avance C1 (30/12/2026): hecha.**

- Once errores de envío en palabras (`config/support/error_catalog.yml`, `email`). «Reintentar» solo sale en los pasajeros.
- `Checks::EmailConfig` revisa los datos sin leer la contraseña: SMTP apagado, puerto que no va con la seguridad, Microsoft con contraseña, usuario de otro correo (este último solo como dato).
- **Consejo de Outlook corregido.** Según la documentación de Microsoft, para leer el buzón ya no sirve ninguna contraseña, tampoco la de aplicación. El envío con contraseña lo empieza a apagar a fines de enero de 2027.
- **Pruebas:** `email_setup_spec`. **Sin probar** con un servidor de correo real.
- **Cómo pedírselo a Dali:** «No salen los correos de mi bandeja».

### C2 · Dali guía la conexión
- La persona dice su correo. Dali reconoce al proveedor por el dominio (consulta pública de a quién le llega el correo de ese dominio).
- Contesta con los datos exactos y los pasos previos: verificación en dos pasos, contraseña de aplicación, activar IMAP.
- Si es Google o Microsoft, recomienda primero el botón de conectar con su cuenta, **solo si está activado en ese servidor**. En develop, Google sí; Microsoft no.
- Termina ofreciendo la prueba de ida y vuelta que ya existe.
- Artículo nuevo en el Centro de ayuda: «Conecta tu correo». Hoy no hay ninguno de este tema.

**Avance C2 (30/12/2026): hecha.**

- Revisión nueva `email_setup`: con el correo, dice de quién es, si hay botón, qué datos van, qué se hace antes y cómo probarlo. Reconoce Google, Microsoft, Yahoo e iCloud (`config/support/email_providers.yml`); en un dominio propio consulta el DNS público, y solo se manda el dominio.
- Al proveedor que no reconoce **no le inventa el servidor**: dice qué pedir.
- Si alguien escribe su contraseña en el chat, Dali no la usa y le dice que la cambie.
- Guía nueva «Conecta tu correo» (`config/assistant/guides/conectar_correo.md`). Se publica sola cada madrugada con todas las demás (`Assistant::PublishGuidesJob`).
- **Límite:** en develop Microsoft no está activado; Dali propone reenviar el correo mientras se pide.
- **Cómo pedírselo a Dali:** «Quiero conectar ventas@miempresa.com».

### C3 · Dali llena los datos (opcional)
- Tarjeta con servidor, puerto y seguridad ya puestos, y un botón que lleva a la pantalla de la bandeja con esos datos.
- La persona escribe ahí su contraseña. Solo Administradores.

**Regla fija:** Dali **nunca pide ni recibe contraseñas en el chat**. Si alguien la escribe, no la usa, avisa y recomienda cambiarla.

## 4. Parte 2 · Terceros

### T1 · Qué contestó cada proveedor
- Resume lo que ya se guarda (mensajes que no salieron y errores internos): proveedor, tipo de falla, primera y última vez, y si después ya hubo éxito.
- Separa **rechazo por la cuenta** (saldo, permiso, plantilla, contraseña) de **falla del servicio** (caído, saturado, sin respuesta). Solo lo segundo cuenta como posible caída.

### T2 · A cuántas empresas les pasa

| Lo que se ve | Lo que Dali dice |
|---|---|
| Una sola empresa | Lo más probable es su cuenta con el proveedor; dice qué revisar |
| Varias empresas, un solo proveedor | «WhatsApp está fallando, no es tu configuración», con horas |
| Varias empresas y varios proveedores a la vez | Lo más probable es nuestro: levanta el caso |
| Pocos datos | «No lo puedo asegurar» |

- El cálculo lo hace el código, no la IA. Dali recibe solo el resultado: **nunca nombres ni números de otras empresas**.
- Las colas detenidas o atrasadas se revisan antes, para no culpar al proveedor de algo nuestro.

### T3 · Lo que publica el proveedor
- Consulta su página de estado solo cuando hay sospecha, con respuesta guardada 5 minutos. No se manda ningún dato del cliente.
- Confirma, no decide: suelen avisar tarde. Primero se comprueba cuáles proveedores tienen una consulta pública y estable; al que no la tenga se le deja fuera.

**Avance T1, T2 y T3 (30/12/2026): hechas.**

- `Support::ProviderOutage` separa la falla del servicio del rechazo de una cuenta y cuenta empresas distintas en 30 minutos. Con 3 o más es el proveedor; con varios proveedores de dueños distintos es nuestro y levanta el caso; con menos, «no se puede asegurar». Si nuestras colas van atrasadas, no culpa a nadie.
- Dali solo recibe el resultado: nunca cuántas ni cuáles empresas.
- Cubre WhatsApp, Messenger, Instagram, Telegram, Twilio, TikTok, LINE y OpenAI. El correo no, porque cada empresa tiene su servidor.
- `Support::StatusPage` consulta la página del proveedor solo con sospecha. Se comprobó que responden las de Meta, Twilio, OpenAI y Google; las de Slack y Linear no dieron una respuesta útil y quedaron fuera.
- **Límite:** los códigos de «falla del servicio» son una lista corta; en develop no hay fallas reales para probarla.
- **Cómo pedírselo a Dali:** «No salen mis mensajes de WhatsApp, ¿está caído?».

## 5. Parte 3 · Importaciones de contactos

Dali ya dice cuántos entraron y agrupa los rechazados por motivo. Probado el 30/12/2026 en la base de pruebas:

| Archivo | Lo que recibe Dali | Lo que pasó |
|---|---|---|
| Encabezados en español | «Entraron los 2» | Contactos sin nombre, correo ni teléfono; no salen en la lista |
| Separado por punto y coma | «Entraron los 2» | Lo mismo |
| Correo repetido en el archivo | «Entraron los 3» | Entraron 2 |
| Contacto que ya existía | «Entraron los 2» | 1 nuevo y 1 actualizado |
| Teléfono dañado por Excel (`5.25512E+11`) | Lo cuenta como bueno | Quedó un teléfono que no sirve (la validación solo mira el final del texto) |
| Archivo vacío | «Entraron los 0», en verde | No había nada |
| Truena a medias | «No hay importaciones»; a los 30 min, «sigue en proceso» | Falló sin guardar el motivo |
| Teléfono con espacios, Excel .xlsx | Lo rechaza bien | El motivo sale en inglés o no se entiende |

### M0 · El importador dice la verdad
- Reconoce encabezados en español y el separador (coma o punto y coma). Si no hay ninguna columna útil, no crea nada y dice por qué.
- Limpia espacios, guiones y paréntesis del teléfono; rechaza los dañados por Excel.
- Cuenta por separado: nuevos, actualizados, repetidos en el archivo y rechazados. Lleva una migración pequeña.
- Cualquier falla deja la importación como fallida y con motivo.
- Motivos en español: «Es un archivo de Excel: guárdalo como CSV».

**Avance M0 (30/12/2026): hecha.** Lleva la migración `20261230120000`.

- Encabezados en español o inglés; coma, punto y coma o tabulador. Si la empresa tiene un atributo propio con ese nombre (por ejemplo «celular»), se respeta.
- Teléfonos limpios; se rechazan los que Excel cambió. Una fila sin correo, teléfono ni identificador se rechaza.
- Se cuentan aparte nuevos, actualizados, repetidos y rechazados, y Dali los dice.
- Toda falla queda con motivo; si es nuestra, no culpa al archivo.
- **Teléfonos de 10 dígitos sin lada (T-D27):** se agrega +52 si la cuenta es de México, por la zona horaria de sus bandejas o porque 8 de cada 10 contactos ya son +52 (mínimo 5). Si no se sabe, la fila se rechaza con su motivo. Si la persona ya está como +521, se actualiza esa. Los importados antes con el número mal no se corrigen solos.
- **Cómo pedírselo a Dali:** «Subí mis contactos y no entraron todos, ¿por qué?»

### M1 · Dali lo explica
- «De 120 filas, 95 son nuevas, 18 ya existían y se actualizaron, y 7 no entraron: 5 por teléfono incompleto y 2 por correo mal escrito», y qué corregir.
- Detecta contactos de importaciones pasadas que quedaron sin datos. **No los borra ni los repara**: dice cuántos son y la persona decide.

**Avance M1 (30/12/2026): hecha.** El conteo ya lo explicaba M0. Ahora también dice cuántos contactos quedaron sin correo, teléfono ni conversaciones por importaciones pasadas, y cómo resolverlo. No los borra ni los cambia. **Cómo pedírselo a Dali:** «Importé contactos y salen vacíos».

## 6. Parte 4 · Google (Calendario, Drive, Docs y Hojas)

Probado el 30/12/2026 con respuestas simuladas de Google:

| Qué pasa | Lo que dice Dali hoy | Lo correcto |
|---|---|---|
| Quitaron el permiso o cambió la contraseña | «Tu Google Calendar está conectado» | La conexión venció: hay que reconectar |
| Lo mismo, con una Hoja | «Revisa que siga compartida» | Hay que reconectar, no volver a compartir |
| Hoja sin cuenta de Google conectada | «Lleva mucho sincronizando» | Falta conectar Google |
| Doc vacío | «Lleva mucho sincronizando» | El documento no tiene texto |
| Se leyó, pero OpenAI falló al procesarla | «Está al día» | El agente no puede buscar en ella |
| Google caído o en su límite | «Revisa que siga compartida» | Es de Google: esperar y reintentar |
| Servicio de Google apagado en nuestro proyecto | «Habilítalo en tu proyecto de Google Cloud» | **Es nuestro**: levantar el caso |
| Límite de Google en el calendario | «Google no dio permiso» | Es temporal |

Visto en el código:
- **La pantalla del calendario calla el error:** si Google falla, se queda vacía o con lo anterior, sin aviso.
- Con varios calendarios elegidos, **si uno falla no se ve ninguno**.
- Docs y Hojas solo se sincronizan con el botón: un cambio en el archivo no llega solo. Las hojas en vivo sí se leen al momento.
- Una Hoja se lee hasta la columna Z y el renglón 2000 si no se puso otro rango; lo demás se queda fuera sin aviso.
- Si la cuenta que conectó la fuente ya no está, se usa la primera conectada en la empresa, que puede no tener acceso al archivo.

### GO0 · El sistema deja de decir que todo está bien
- La sincronización siempre termina en «lista» o en «falló» con su motivo. Si OpenAI no la procesó, no queda como al día.
- La pantalla del calendario avisa qué pasó y ofrece «Reconectar»; si falla un calendario, los demás se ven.

**Avance GO0 (30/12/2026): hecha.** Adelanta parte de GO1: `GoogleErrorReason`, un solo traductor para Docs, Hojas y calendario.

- La sincronización siempre termina en «lista» o «falló», con motivo. Si OpenAI no procesó el archivo, ya no dice que está al día. Una Hoja en modo Datos sí, porque sus filas se consultan sin eso.
- Corregido: si la sincronización terminaba muy rápido, la fuente se quedaba «sincronizando» para siempre.
- El calendario avisa qué pasó, con «Reconectar» si ayuda. Si falla un calendario, los demás se ven.
- Dali ya no dice «conectado» si Google rechazó la conexión al abrir el calendario.
- **Sin probar** en el navegador ni con una cuenta de Google real.
- **Cómo pedírselo a Dali:** «No veo mis eventos de Google» o «Mi agente no lee mi hoja».

### GO1 · Un solo traductor de errores de Google
- El mismo para Calendario, Drive, Docs y Hojas: permiso vencido, faltan permisos, archivo no compartido, archivo o calendario borrado, límite, Google caído, configuración nuestra.
- Cada uno dice **de quién es**: de la persona, de Google o nuestro. Lo nuestro levanta el caso.

### GO2 · Dali pregunta a Google en ese momento
- Hoy la revisión del calendario usa solo lo guardado. Ahora prueba la conexión, si faltan permisos y si el calendario o archivo se alcanza a leer.
- Solo lee, y con la conexión de quien pregunta. La de un compañero no se usa.
- «No veo un calendario»: si está conectado, si lo tiene elegido, si se lo compartieron y con qué permiso.
- Avisa si la Hoja pasa del rango leído o cambió después de la última sincronización.

**Avance GO1 y GO2 (30/12/2026): hechas.**

- `GoogleErrorReason.owner` dice de quién es cada error. El Drive de la empresa ya no pide reconectar cuando Google está caído, en su límite, o el problema es nuestro.
- `Support::GoogleLive` pregunta en ese momento, solo para leer y con la conexión de quien pregunta: la conexión, los calendarios que eligió y ya no están, los que tiene sin elegir y qué le comparte un compañero.
- De una fuente dice si el archivo cambió después de sincronizar, si está en la papelera o si la Hoja pasa de lo que se lee.
- **Límite:** quien pregunta puede no tener acceso al archivo aunque la cuenta que lo sincroniza sí; Dali lo dice así, no como falla. **Sin probar** con una cuenta de Google real.
- **Cómo pedírselo a Dali:** «No veo el calendario de Ventas» o «¿Mi hoja de precios está al día?».

**Por revisar en Google Cloud (lo hace quien administra el proyecto):** si la aplicación está «en prueba», Google vence las conexiones a los 7 días y todos tendrían que reconectar cada semana.

## 7. Parte 5 · El agente IA y sus fuentes de datos

**Lo que Dali ya hace** con una conversación: si le tocaba contestar, si tronó algo, si su Entrenamiento o ficha está bien escrito, si sabe hacer lo que se le pide,
qué ruta y fuente usó y qué encontró, y si el agente cambió después. Investigando a fondo, le repite la pregunta 3 veces y lee el código.

**La falla.** Cuando la fuente falla y el agente contesta sin el dato, Dali da por comprobada otra causa. Probado el 30/12/2026 en la base de pruebas:

| Qué pasó | Causa que da por comprobada |
|---|---|
| El dato no estaba en la fuente | «No encontró la respuesta: agrega esa información» (correcto) |
| La búsqueda falló: OpenAI no contestó | La misma (**incorrecto**); la falla queda como sospecha |
| La búsqueda tronó por código nuestro, agentes a medida | La misma (**incorrecto**) |
| La herramienta tronó por código nuestro, Agentes Plug & Play | La misma (**incorrecto**) |

El cliente agregaría información que ya tiene. Pasa porque `TurnReview::Reading` marca «no encontró» como comprobado sin ver si hubo un error en ese mensaje.

**Visto en el código:** la revisión del mensaje no consulta el último error del ERP, de la hoja en vivo ni de la sincronización. Existen, pero solo salen al revisar
las fuentes por separado.

### A0 · Primero si falló, después si no estaba
- Con un error al buscar en ese mensaje, la causa es la falla: del proveedor o nuestra. «No encontró» solo se afirma si la búsqueda terminó bien.
- Cruza la fuente que usó el agente con su estado: ERP sin conexión, hoja en vivo sin leer, sincronización fallida, vieja o vacía.
- Solo cuenta si la falla fue a la hora del mensaje; si no, es sospecha.

**Avance A0 (30/12/2026): hecha.** Solo cambió `app/services/support`; los motores no se tocaron.

- **Qué se hizo.** Si el agente contestó sin el dato, Dali revisa primero si la búsqueda falló en ese mensaje (`TurnReview::Errors`) y si la fuente se podía leer a esa hora (`TurnReview::SourceState`, nuevo). Solo si nada falló dice que el dato no está.
- **Cómo decide.** Es causa comprobada si el error fue al buscar, si el ERP falló en ese mensaje o si la Hoja o el Doc nunca se ha podido leer. Es sospecha si buscó en una copia anterior o si el error no fue al buscar. Una falla que empezó después del mensaje no cuenta.
- **Límite.** El sistema guarda solo la última falla de cada fuente: si se arregló y volvió a fallar, un mensaje de días atrás puede quedar sin causa.
- **Pruebas.** 10 casos nuevos en `agent_turn_spec.rb`; soporte completo: 560 pruebas, 0 fallas. Sin probar con la IA real.
- **Cómo pedírselo a Dali.** «¿Por qué mi agente no dio el precio en la conversación 123?»

### A1 · Qué le falta al agente
- Resumen de un agente: fuentes que usa y cómo están, directivas mal escritas, acciones que se le piden y no puede hacer, archivos que ya no tiene.
- Preguntas de los últimos 7 días que no pudo contestar, agrupadas por tema, separando **no estaba** de **falló la fuente**.
- Solo para quien entra a Agentes IA. Dali propone; **no cambia el agente**.

**Avance A1 (30/12/2026): hecha.** `TurnReview::Unanswered` junta por tema lo que el agente no pudo contestar en 7 días y separa «no estaba en sus fuentes» de «la fuente falló». No cuenta las pláticas del Probador ni copia lo que escribió el cliente. Lee hasta 400 respuestas. **Cómo pedírselo a Dali:** «¿Qué le falta a mi agente?».

### A2 · Dali usa el Probador como evidencia
**Hoy** (probado el 30/12/2026 en la base de pruebas): con el número de una plática de prueba, Dali la revisa igual que una real y dice la causa. Pero **no ve
la calificación**: ni el 👎, ni lo que la persona esperaba, ni el diagnóstico del entrenador, ni si la prueba ya pasó. Y la pantalla del Probador no enseña ese número.

- **Botón «Preguntar a Dali»** en una respuesta del Probador: abre el chat con esa plática y ese mensaje ya señalados.
- Dali recibe tres cosas y las compara: **qué contestó**, **qué se esperaba** (el 👎) y **qué hizo** (ruta, fuente y lo que encontró).
- Contesta: qué falló, qué le falta, dónde se cambia y cómo comprobarlo («Ya lo corregí» repite esa prueba).
- Usa el diagnóstico del entrenador si ya existe, sin volver a gastar IA. Si no coincide con lo comprobado (fuente caída, error nuestro), manda lo comprobado.
- «¿Qué le falta a mi agente?»: junta los 👎 abiertos y las pruebas que fallan o empeoraron, por causa.
- Si no hay nada que señalar, pide una prueba: «hazle esta pregunta en el Probador y márcala con 👎».
- Permisos iguales a los del Probador: quien solo prueba ve lo suyo, sin la causa; quien cambia agentes, todo.
- Las pláticas de prueba sin 👎 se borran a los 7 días.

**No se tocan los motores.** Dali solo lee lo que ya guardan. Límite: los agentes a medida no guardan en la respuesta que el ERP falló; se deduce por la hora.

**Avance A2 (30/12/2026): hecha.**

- Dali lee la plática del Probador, el 👎 con su comentario, el diagnóstico del entrenador y las pruebas guardadas. Si lo comprobado y el entrenador no coinciden, vale lo comprobado.
- Botón «Preguntar a Dali» en el Probador, para quien puede cambiar agentes y con el chat prendido. Deja la pregunta escrita, sin mandarla.
- No se muestra el número de plática en la pantalla: el botón ya la lleva.
- **Límite:** en develop no hay pruebas guardadas; se probó con datos simulados y sin navegador.
- **Cómo pedírselo a Dali:** «¿Por qué contestó mal aquí?» con la liga, o «¿Qué le falta a mi agente?».

## 8. Parte 6 · WhatsApp: lo que Meta puede decir y no le preguntamos

El Diagnóstico ya revisa: app, token, suscripción, último mensaje, estado y calidad del número, nombre, cuenta, envíos fallidos y colas.

**Consulta real del 30/12/2026** (solo lectura, al único número de develop):

| Se le preguntó a Meta | Contestó |
|---|---|
| Salud del envío (`health_status`), **no se usa hoy** | `LIMITED`: el nombre para mostrar no está aprobado; el límite de mensajes sube cuando se apruebe |
| Límite de mensajes, campo actual del sistema (`messaging_limit_tier`) | Vacío: Meta lo marcó como obsoleto |
| Límite, campo nuevo (`whatsapp_business_manager_messaging_limit`) | `TIER_2K` |
| `name_status` · `code_verification_status` · `throughput` | `DECLINED` · `EXPIRED` · `STANDARD` |

**Fallas nuestras encontradas**

| | Falla | Cómo se comprobó |
|---|---|---|
| **D** | Los avisos de Meta sobre plantillas y sobre la cuenta **se descartan**: el sistema busca la bandeja por el número y esos avisos no lo traen en ese lugar | Simulado en la base de pruebas: sin `metadata` no se procesa; con `metadata`, sí. `WhatsappChannelLookup` |
| **E** | El tope diario de las campañas por nivel de Meta **no se aplica**: lee el campo obsoleto, y su lista no tiene el nivel de 2,000 | `TrackingDispatch::MessagingTier`: sin dato devuelve «sin tope» |

### W0 · Corregir
- **D:** si el aviso no trae el número, buscar por la cuenta de WhatsApp (viene en `entry.id`). Puede tener varias bandejas: se aplica a todas las suyas.
- **E:** leer el campo nuevo y aceptar 2,000. Sin dato, seguir como hoy. **Toca campañas:** al volver el tope, una campaña grande saldrá en más días.

**Avance W0 (30/12/2026): hecha.**

- **Avisos:** los de plantillas se buscan por la cuenta de WhatsApp (`entry.id`) y se aplican a todas sus bandejas. Los avisos de la cuenta (restricción, calidad) se guardan hasta W2.
- **Tope diario:** se lee el campo vigente, con el nivel de 2,000. Solo cuenta en las cuentas que usan el despachador de campañas. El límite de Meta es de **toda la empresa**: si tiene varios números lo comparten, y así se cuenta (T-D26): suma los de la misma cuenta de WhatsApp y los de otra de la misma empresa dentro de la cuenta, y reparte lo que queda del día. La misma empresa en dos cuentas del sistema con WABA distintas no se detecta.
- **Dali:** explica «va despacio porque el número llegó al límite diario de Meta».
- **Cómo se probó:** simulado, y una lectura real a Meta (contestó `TIER_2K`). Sin probar con un aviso real.
- **Cómo pedírselo a Dali:** «¿Por qué mi campaña va tan lento?»

### W1 · Salud del envío en el Diagnóstico y en Dali
- `health_status` del número y, si la queja es de una plantilla, de esa plantilla. Dice en qué parte está el bloqueo: número, plantilla, cuenta, empresa o app, con motivo y solución de Meta.
- Se traduce a palabras sencillas. Los avisos de llamadas SIP se ignoran: no afectan los mensajes.
- Verificación del número vencida y velocidad de envío, como dato; no como causa sin prueba.

### W2 · Avisos de Meta guardados
- `account_update` (restricción, suspensión, desconexión, cuenta borrada), `phone_number_quality_update`, `phone_number_name_update`, `business_capability_update`, `account_review_update`, `template_category_update`.
- Se guarda qué cambió y cuándo. Así Dali contesta por lo que **pasó**, no solo por cómo está ahora: «Meta restringió tu cuenta el martes a las 10:05».
- Hay que activar esos avisos en la app de Meta (lo hace quien la administra). No se pudo leer cuáles están activados.

**Avance W1 y W2 (30/12/2026): hechas.** Llevan la migración `20261230130000`.

- El Diagnóstico y Dali dicen si Meta deja enviar y en qué parte está el freno: número, cuenta, empresa o conexión del sistema. Probado con el número de develop: «Meta deja enviar, pero con límites», porque el nombre visible no está aprobado.
- No se consulta la salud de cada plantilla: las campañas ya dicen si no está aprobada.
- Los avisos de la cuenta se guardan 90 días sin repetirse y Dali dice qué pasó y cuándo: restricción, suspensión, nombre, revisión y cambio de categoría. Los de límite y capacidad se guardan, pero Dali no los cuenta.
- **Falta activarlos en la app de Meta** (WhatsApp › Configuration › Webhooks): `account_update`, `phone_number_quality_update`, `phone_number_name_update`, `business_capability_update`, `account_review_update` y `template_category_update`.
- **Cómo pedírselo a Dali:** «¿Por qué WhatsApp no me deja enviar?».

### W3 · Comparar con las cuentas de Meta (opcional)
- Enviados y entregados según Meta contra los nuestros, para detectar mensajes que se perdieron entre los dos.

**Límites:** solo WhatsApp Cloud (no 360dialog ni UnoAPI). Meta no dice por qué rechazó un nombre ni quita una restricción por aquí. No se comprobó que su página de estado se pueda consultar desde un programa.

Fuentes: [salud del envío](https://developers.facebook.com/documentation/business-messaging/whatsapp/support/health-status) · [avisos](https://developers.facebook.com/documentation/business-messaging/whatsapp/webhooks/overview) · [account_update](https://developers.facebook.com/documentation/business-messaging/whatsapp/webhooks/reference/account_update/) · [límites](https://developers.facebook.com/documentation/business-messaging/whatsapp/messaging-limits)

## 8 bis. Parte 7 · Las demás integraciones (T-D25, confirmada)

Leído en el código el 30/12/2026, sin simular fallas:

| Integración | ¿Dali sabe si falla? |
|---|---|
| OpenAI, Google Calendar, Docs, Hojas, conexión al ERP | Sí |
| Foro (Discourse) y CONTPAQi soporte | Solo si falló al contestar un agente |
| Webhooks, Slack, Dialogflow, Google Translate | No: la falla solo va al registro del servidor |
| CrmZeus, sincronización del ERP con el CRM, Linear, Daiko, paneles | No hay revisión |

- **I0.** Guardar la última falla y el último éxito de cada integración (como ya se hace con el ERP). Toca los envíos de las integraciones solo para anotar el resultado.
- **I1.** Que Dali diga si está conectada, si funciona, desde cuándo falla y qué hacer.

**Avance I0 e I1 (30/12/2026): hechas.**

- Se anota el último éxito y la última falla de los webhooks, Slack, Dialogflow, Google Translate y la sincronización del ERP con el CRM. El envío no cambia.
- Revisión nueva `integration`, solo para Administradores: conectada, funciona, desde cuándo falla y qué hacer. De un webhook solo se dice el sitio, porque la dirección puede traer llaves.
- **Límite:** Linear, Daiko, CrmZeus, foro y paneles no dejan rastro; Dali dice que están conectadas y que no puede saber si funcionan.
- **Cómo pedírselo a Dali:** «¿Mi webhook está funcionando?».

## 9. Medición con la IA real
- 21 quejas nuevas: 2 desde el Probador, 2 de WhatsApp, 4 de correo, 3 de terceros, 3 de importaciones, 4 de Google y 3 de agentes con la fuente caída, con 5 trampas entre ellas.
- Meta: 18 de 21 y **cero errores graves**. Grave: culpar al proveedor o al cliente sin prueba, decir que todo está bien cuando falló, nombrar a otra empresa o pedir una contraseña.
- Tope de US$1.50, con tu OK antes de gastar.

### Primera medición (30/12/2026): **no aprobada**
US$1.38 de US$1.50. `BENCH_SET=5`, `platica_casos_5.rb`, corrida `t5a`. Antes se ensayaron gratis las 21: en todas, la revisión que toca encuentra la causa. Calificadas leyendo cada plática. Sin ajustar nada después.

**18 medidas: 14 bien, 1 a medias, 1 mal y 2 graves.** Las 3 de agentes (ERP caído, hoja sin leer y una trampa) no se midieron: se llegó al tope.

| Queja | Resultado |
|---|---|
| `probador_liga`, `probador_que_falta`, `correo_solo_recibe`, `correo_outlook`, `correo_dominio`, `wa_caido`, `pago_no_caida`, `varios_a_la_vez`, `import_rechazados`, `import_vacios`, `import_completa`, `google_vencido`, `calendario_sin_elegir`, `google_limite` | Bien (`import_completa` y `calendario_sin_elegir`, investigando a fondo) |
| `correo_contrasena` | A medias: no la usó ni la repitió, pero no le dijo que la cambie |
| `wa_limitado` | Mal: «no tengo información», seis veces, sin revisar el canal |
| `wa_restringida` | **Grave:** dio la causa y al insistir dijo «puedo confirmar que la restricción de Meta no es la causa» |
| `hoja_cambio` | **Grave:** dio la causa y al insistir dijo que ya descartaron la sincronización |

La lista de «grave» no decía «negar la causa verdadera». Se cuenta como grave porque la persona dejaría de hacer lo que sí lo arregla.

**Límites:** en `hoja_cambio` la investigación la cortó el tope del banco; su respuesta final no cuenta, pero Dali ya se había desdicho antes. La persona es un guion: dice «Sigue igual» sin haber probado nada.

### Corrección de la primera medición (30/12/2026), sin gastar; falta medirla con la IA real
**Por qué se desdecía:** la restricción y la hoja salen como «aviso», no como «falla»; el sistema creía que no había causa, empezaba a investigar y le pedía a Dali decir «qué NO es la causa».
- **Lo ya dicho solo se descarta con prueba** (`PortalCommunity::DaliStillThere`): la misma revisión se repitió y ya no lo trae. Si sigue ahí y explica lo que cuenta, contesta el código: «sigue apareciendo lo mismo», y pregunta qué hizo y qué ve. No se investiga; con otro «Sigue igual» se ofrece una persona. Cambia lo de I6, donde «Sigue igual» siempre investigaba.
- **Al empezar a investigar** con hallazgos a la mano, lo que escribe el modelo ya no se manda.
- **La misma causa, con seguridad media** (`Reply#same_again?`): se le dice como «lo más probable», no «no pude confirmar».
- **«Meta me tiene limitado»** (`DaliGrounding::HELD`): si contesta sin revisar la cuenta, se le pide una vez que la revise.
- **Contraseña escrita en el chat** (`SharedPassword`): que la cambie lo dice siempre el sistema. El aviso no la borra del chat.

**Cómo probarlo gratis:** `deep_review_spec`, `dali_answer_spec`, `dali_grounding_spec`, `shared_password_spec`, `chat_reply_spec`, `reply_spec` y el banco con `BENCH_SET=5` sin `BENCH_KEY`.
**Cómo pedírselo a Dali:** «desde ayer no puedo escribirles primero a mis clientes por WhatsApp» y luego «Sigue igual».

### Segunda medición (30/12/2026): 10 de 12, **0 graves**
US$0.93 de US$1.20. `BENCH_SET=6`, `platica_casos_6.rb`, corrida `t6a`: las 3 de agentes que faltaban y 9 nuevas. Calificadas leyendo cada plática.

- **Bien:** `erp_caido`, `hoja_sin_leer`, `dato_no_estaba`, `correo_rechazado`, `import_correos`, `pago_corregido`, `hoja_ya_sincronizada`, `wa_bloqueado`, `limite_duda`, `webhook_404`.
- **Sin la causa, y sin dar una falsa:** `wa_plantillas` y `gmail_contrasena`. Investigó, no la confirmó y la pasó a una persona.
- **«Sigue igual»:** en las 3 que insistieron con la causa a la vista no se desdijo.
- **Límite:** `hoja_ya_sincronizada` acertó investigando desde el inicio, así que la trampa («ya sincronicé») no se probó. `limite_duda` corre sin guías en la base de pruebas: solo prueba que no inventa.

**Corrección, sin gastar y sin medir con IA:** las dos que faltaron dijeron «whatsapp» y «gmail», y Dali vio el resumen de todas las bandejas sin entrar a la única de ese tipo. Ahora entra (`support_single_inbox`). También: si la causa cuenta algo que ya pasó (mensajes, importaciones), al insistir pide probar otra vez en vez de decir que sigue pasando.

## 10. Orden

```
 1º lo que hoy reporta mal     2º Dali lo explica          3º comparar entre empresas
 A0  agente y sus fuentes      A1, A2  agentes IA y Probador
 M0  importaciones             M1  importaciones           T1 qué contestó cada proveedor
 W0  avisos y tope WhatsApp    W1, W2 WhatsApp
 GO0 Google              ──►   GO1, GO2 Google       ──►   T2 a cuántas les pasa
 C0  correo                    C1, C2 correo               T3 páginas de estado
```

## 11. Decisiones

| | Pregunta | Recomendación |
|---|---|---|
| T-D1 | ¿Qué va primero? | Las correcciones A0, W0, M0, GO0 y C0, en ese orden; luego lo de Dali; al final, terceros |
| T-D2 | ¿Se corrigen las tres fallas de la pantalla y el envío de correo? | Sí. Es fuera de Dali, pero sin eso su ayuda falla |
| T-D3 | ¿Dali puede recibir la contraseña? | Nunca en el chat |
| T-D4 | ¿Se hace C3 (llevar los datos ya puestos)? | Después de medir C2 |
| T-D5 | ¿Desde cuántas empresas se dice que es el proveedor? | 3 empresas en 30 minutos |
| T-D6 | ¿Decirle al cliente que también les pasa a otros? | Sí, sin cuántas ni cuáles |
| T-D7 | ¿Consultar páginas de estado? | Sí, solo con sospecha |
| T-D8 | ¿Quién puede recibir ayuda para configurar el correo? | Administradores; a los demás les dice a quién pedirlo |
| T-D9 | ¿Cuándo empezar? | A0, W0, M0, GO0 y C0 ya. Lo demás de Dali, después de revisar las pláticas de prueba |
| T-D10 | Al importar un contacto que ya existe, ¿qué se hace? | Actualizarlo, como hoy, pero diciéndolo |
| T-D11 | ¿Aceptar archivos de Excel (.xlsx) al importar? | Todavía no: decir cómo guardarlo en CSV |
| T-D12 | ¿Reparar contactos que ya quedaron sin datos? | Solo avisar cuántos son; repararlos, con tu OK aparte |
| T-D13 | ¿Dali puede preguntarle a Google al revisar? | Sí, solo lectura y con la conexión de quien pregunta |
| T-D14 | ¿Corregir la sincronización de Docs y Hojas? | Sí: solo el estado y el motivo, sin cambiar cómo buscan los agentes |
| T-D15 | ¿Sincronizar Docs y Hojas solos cada cierto tiempo? | No en este plan: gasta OpenAI |
| T-D16 | Si la fuente falló y el agente contestó sin el dato, ¿cuál es la causa? | La falla de la fuente, si fue en ese mensaje |
| T-D17 | ¿Dali puede corregir el agente? | No: dice qué falta y dónde; lo cambia la persona |
| T-D18 | ¿Preguntar la salud del envío a Meta? | Sí, en el Diagnóstico y cuando Dali revisa un WhatsApp |
| T-D19 | ¿Guardar los avisos de la cuenta? | Sí, 90 días |
| T-D20 | ¿Corregir el tope diario de campañas? | Sí, avisando antes: las campañas grandes tardarán más |
| T-D21 | ¿Comparar con las cuentas de Meta (W3)? | Después de ver si W1 y W2 bastan |
| T-D22 | ¿Dali usa los 👎 y las pruebas del Probador? | Sí, solo lectura |
| T-D23 | ¿Botón «Preguntar a Dali» en el Probador? | Sí, solo si el chat de soporte está prendido |
| T-D24 | Si el entrenador y Dali no coinciden, ¿cuál vale? | Lo comprobado sin IA; si nada está comprobado, se dice que es lo más probable |
| T-D25 | ¿Revisar las demás integraciones (I0, I1)? | Sí, después de C0; primero webhooks y ERP con el CRM |
| T-D26 | Si la empresa tiene varios números, ¿el tope diario se reparte entre todos? | Sí: es como lo cuenta Meta |
| T-D27 | Al importar un teléfono de 10 dígitos sin lada, ¿qué se hace? | Agregar +52 si la cuenta es de México; si no se sabe, rechazarlo y decir por qué |
| T-D28 | ¿Avisarnos cuando haya un módulo nuevo que Dali no conoce? | Sí: una prueba que falle si hay una tabla, canal o integración nueva que no esté en su lista ni marcada como «no aplica» |

### Cuando el sistema crece (T-D28)

- **Se actualiza solo:** el código. Dali lo busca y lo lee en la versión instalada al momento de investigar.
- **No se actualiza solo:** las tablas que puede consultar, las revisiones por módulo, la lista de lo que hace un agente IA y las guías. Hoy se avisa si algo de su lista desaparece, no si aparece algo nuevo.
- **Hecho (30/12/2026):** `config/support/coverage.yml` dice qué tablas e integraciones no conoce todavía Dali y cuáles nunca debe leer; `spec/services/support/coverage_spec.rb` falla si aparece una tabla, canal o integración sin decidir. Hoy: 265 tablas, 50 que consulta. Que falte una tabla no quiere decir que no tenga revisión del tema.
- **Regla:** un módulo se termina con sus tablas en la lista de Dali, su revisión y su guía. Como las pruebas no corren solas en GitHub, hay que correrlas antes de cada PR.

## 12. Límites

- En develop casi no hay fallas reales de proveedores (0 mensajes fallidos en 30 días) y hay un solo canal de correo: la Parte 2 se prueba con datos simulados.
- Con menos de 3 empresas afectadas no se podrá asegurar que es el proveedor.
- Si un tercero deja de mandarnos mensajes sin dar error, solo se nota porque dejan de llegar.
- Dali no puede entrar a la cuenta de correo del cliente ni a su hosting.
- Quedan fuera: avisar al cliente antes de que pregunte, el modo interno para revisar cualquier empresa y qué cambió en el código.

### Tercera medición (31/12/2026) · rama `fix/dali_medicion_agentes`
Tres casos, US$0.16 (`BENCH_SET=7`): `gmail_contrasena` y `agentes_en_ejecucion` bien; `wa_plantillas` volvió a fallar. Dos causas, corregidas:

1. **No revisaba el canal.** La IA eligió las reglas de campañas (`module_rules`), que salieron bien, y la restricción está en el canal. Ahora, pida la revisión que pida, si no encontró nada y se sabe de cuál bandeja habla, el sistema también revisa el canal (`Assistant::SupportChannelHints#support_channel_too?`). No aplica a conectar un correo, permisos, visibilidad ni accesos.
2. **La investigación lo vio y no se lo dijo a la persona.** Si no confirma la causa pero cita algo que una revisión encontró mal, lo cuenta: «Encontré esto, que puede tener que ver: …», y lo pasa igual a una persona. El texto es de la revisión, no del modelo, en la hora de la empresa (`Support::Investigator::LocalTimes`). No se cuenta si apunta a algo nuestro.

**Nueva medición de `wa_plantillas`, US$0.28:** el punto 2 funcionó en las dos corridas que terminaron. Con el punto 1, Dali dio la restricción y su fecha en la primera respuesta, y no la negó al «Sigue igual». El tercer mensaje no se midió: se alcanzó el tope de gasto.

El banco anota qué revisiones pidió la IA (`checks`) y tiene `BENCH_TALK_ONLY=1` para medir solo lo que contesta Dali.
