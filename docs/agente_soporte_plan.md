# Plan · Agente de soporte dentro de Dali

Versión 1.4 · 22/12/2026 · rama `feat/agente_soporte` (desde develop e92715c91) · D1–D15 confirmadas · **F0–F18 hechas** (v1.3 completa) · §10.2 D16 «Dali arregla»: D16a–D16f confirmadas como se recomendaron, **F19–F23 hechas** (v1.4 completa) · D17a–D17b confirmadas

## 1. Qué se quiere

Que el usuario **sepa la causa** cuando algo del sistema no le funciona, sin que nadie de Kontrolya tenga que
entrar a su cuenta. Es el soporte de todos los días:

> «no recibo mensajes de mi WhatsApp» · «no me llegan los correos» · «no puedo guardar un contacto» ·
> «¿cómo funcionan las organizaciones? no me funciona» · «mi agente no contesta» · «mi campaña no envía»

Hoy Dali **explica** con las guías. El agente de soporte además **revisa**: pregunta lo que le falta («¿cuál
campaña?»), mira los datos de la cuenta de quien pregunta, dice la causa en palabras sencillas y qué hacer, y si
no se resuelve levanta un caso a soporte con lo que encontró.

Mismo cerebro y mismas herramientas en los dos lugares:

```
          ┌──────────────────────────── Agente de soporte ────────────────────────────┐
          │  entender → preguntar lo que falta → revisar (4 capas) → explicar → caso   │
          │  todo de SOLO LECTURA, con los permisos de quien pregunta                  │
          └───────────────▲─────────────────────────────────────────▲──────────────────┘
                          │                                         │
     Dali dentro del sistema (panel)                 Chat del Centro de ayuda «Guías de Dali»
     ya sabe quién es, su cuenta y permisos          ya exige sesión del sistema; pregunta de
                                                     cuál empresa si tiene varias
```

## 2. Las 4 capas

Ninguna revisión sola cubre todo. Juntas, cubren el soporte diario:

```
 "no me funciona X"
        │
        ├─ ① Revisión del tema ──────────── ¿está bien configurado y conectado?
        │                                   canales · mensajes · agente IA · campañas · cuenta
        │
        ├─ ② ¿Puedes hacerlo? ───────────── permisos: rol, área apagada, «solo lo tuyo», módulo apagado,
        │                                   no eres miembro de la bandeja
        │
        ├─ ③ Lo que te salió en pantalla ── el error EXACTO que vio al guardar/abrir algo     ← NUEVO
        │                                   + «probar sin guardar» (contacto, organización…)
        │                                   cubre todo lo que no tiene revisión propia
        │
        └─ ④ ¿Es falla nuestra? ─────────── colas atrasadas, bandeja sin repartir, servicio caído,
                                            Meta caída → lo dice claro y levanta el caso solo
```

Orden en que Dali las usa: si el usuario habla de un error al hacer algo → ③ primero; si habla de algo que «no
llega / no sale / no contesta» → ① y ④; si dice «no me deja / no me aparece» → ②. Siempre puede combinar.

## 3. Cobertura del soporte diario

| Lo que dice el usuario | Capas | Qué revisa |
|---|---|---|
| «No recibo mensajes de WhatsApp» | ① ② ④ | Diagnóstico de WhatsApp Cloud completo (token, webhook suscrito, número, último entrante); **y además** si sí llegan pero él no los ve: no es miembro de la bandeja, se asignan a otro y tiene «solo lo mío», o el reparto automático se atoró. |
| «Mi WhatsApp no envía» | ① ④ | Token, número, límite de Meta, calidad, envíos fallidos con el error traducido (plantilla rechazada, fuera de las 24 h, número sin WhatsApp), cola atrasada. |
| «No me llegan los correos» | ① ② ④ | Correo desconectado o pide reconectar (Gmail/Microsoft), errores de conexión, **última lectura del buzón y último error** (hoy no se guarda: se agrega en F3), último correo recibido, si es miembro de la bandeja. |
| «Mis correos no salen» | ① ④ | SMTP/proveedor, errores al enviar, mensajes fallidos con su error. |
| Facebook, Instagram, TikTok, Telegram, Line, SMS, chat del sitio, API | ① ② | Conectado o desconectado, errores de conexión, último entrante y saliente, fallidos con error; chat del sitio: instalado en la página (último visitante). |
| «No puedo guardar un contacto» | ③ ② | El error exacto que le salió (correo o teléfono ya registrado — en qué contacto —, teléfono mal escrito, límite de contactos alternos); si no tiene permiso de escribir en Clientes; **probar sus datos sin guardar** para decirle qué está mal. |
| «Las organizaciones no me funcionan» | guías + ② ③ | «Cómo funciona» lo contestan las guías; «no me funciona»: no tiene el área Clientes, ve solo las suyas, o el error exacto que le salió. |
| «No me aparece X / no me deja hacer X» | ② | Su rol, sus áreas (ver / escribir / solo lo suyo), los módulos de la empresa y quién los prende. |
| «Mi agente IA no contesta» | ① ④ | Bandeja con agente, agente prendido, llave de OpenAI o días de IA, conversación con un humano (la IA se calla), campaña pausada que lo calló, errores recientes de OpenAI; **y en una conversación concreta, por qué no contestó** (se reusa la traza del probador de agentes, `AgentTester::Trace`). |
| «Mi agente contesta mal» | guías + ① | La traza de esa respuesta (qué ruta y qué fuentes usó) y la liga al Asistente de Agentes IA para corregirlo. *No reescribe el agente.* |
| «Mi campaña no envía / solo salieron 20» | ① | Pausada y por qué, programada/terminada, horario laboral, tope diario, contactos por estado y motivo, bandeja (→ canal) y fallidos (→ mensajes). |
| «¿Tengo el módulo…?» | ① | Ya existe (`account_status`): módulos, IA, almacenamiento. |
| Todo lo que dejó un error en pantalla | ③ | El registro de errores. |

**Lo que no podrá saber** (y lo dice así, levantando el caso con lo que sí revisó): el celular del cliente
final, fallas internas de Meta que Meta no reporta, el internet o navegador del usuario, y errores de pantalla
que no dejaron rastro.

## 4. Lo que ya existe (y se reutiliza)

| Pieza | Dónde | Para qué sirve aquí |
|---|---|---|
| Identidad en el chat de Dali | `PortalCommunity::Visitor.from_panel_session` | El chat del portal de Dali **ya exige sesión** (cookie `cw_d_session_info`, mismo dominio, token validado). |
| Permisos | `Access::Grant.for(account_user)` | Rol, áreas, «solo lo suyo»: base de la capa ②. |
| Módulos | `Kontrolya::Modules` | Qué está prendido en la empresa. |
| Dali con herramientas | `Assistant::Chat` + `Assistant::Tools` | El motor; se suma la familia `SupportTools`. |
| Chat del portal | `PortalCommunity::ChatAnswer` | Hoy solo artículos; se le agrega el desvío a soporte. |
| Salud de WhatsApp | `Whatsapp::HealthCheckService` (R0–R9, incluye cola) | Capa ① y parte de ④. |
| Canales desconectados | `Reauthorizable` (correo, WhatsApp, Facebook, Instagram, TikTok) | `reauthorization_required?`, `authorization_error_count`. |
| Mensajes fallidos | `messages.status = failed` + `external_error` | El error del proveedor, a traducir. |
| Campañas | `TrackingCampaign` + `entries` (`status`, `reason`) | Capa ①. |
| Traza del agente IA | `AgentTester::Trace` (`content_attributes['traza' / 'motor2']`) | Por qué contestó o no. |
| Casos | `propose_create_case` (panel), `PortalCommunity::ChatCase` (portal) | Escalar con el diagnóstico. |

**Lo que falta y hay que construir:**
- **Registro de errores por usuario** (capa ③): hoy no se guarda nada (Sentry está apagado).
- **Última lectura del buzón de correo y su último error**: hoy solo se cuenta el número de errores.
- **Explicación de permisos** (capa ②) en palabras: hoy el `Grant` responde sí/no, no el porqué.
- **Revisiones por canal** que no sean WhatsApp Cloud.

## 5. Capa ③ · Registro de errores por usuario (lo nuevo)

```
 Pantalla (panel)                      Servidor                              Dali
 ─────────────────                     ────────                              ────
 Guardar contacto ──► POST /contacts ──► 422 «email ya existe»
                                         │
                                         ▼
                              support_error_events  (por usuario y cuenta, 14 días)
                              { cuándo, pantalla, acción, código, mensaje, registro }
                                                                         ◄── "no puedo guardar un contacto"
                                                                             lee los últimos de ESA persona:
                                                                             «No se guardó porque ese correo ya
                                                                              lo tiene Juan Pérez (abrir)».
```

- Se guarda en el servidor, para las respuestas de error (422 / 403 / 404 / 500) de la API del panel, con
  mensajes ya legibles; sin el cuerpo de lo que se envió (nada de contraseñas ni datos completos), solo los campos
  que fallaron.
- **Probar sin guardar:** para contactos y organizaciones, Dali puede validar los datos que el usuario dice que
  quiere guardar (las mismas validaciones del modelo, sin guardar) y decirle qué está mal.
- Los 500 (falla nuestra) además cuentan para la capa ④.

## 6. Cómo funciona una conversación

```
 Usuario: "no puedo guardar un contacto"
   │
   ▼
 ① ¿Es de SU cuenta?  ("no me funciona…" vs "cómo se hace…")   no → guías, como hoy
   ▼ sí
 ② ¿Quién es?  panel: ya se sabe · portal: su sesión (si no: «Inicia sesión para revisar tu cuenta»)
   ▼
 ③ ¿De qué empresa?  una → esa · varias → [Kontrolya] [Grúas del Norte]
   ▼
 ④ ¿Qué falta?  pregunta con SUS opciones:  "¿Cuál bandeja?"  [WhatsApp Ventas] [Correo soporte]
   ▼
 ⑤ Revisa las capas que tocan ──► hallazgos: { estado, qué, por qué, qué hacer, dónde }
   ▼
 ⑥ Explica en palabras sencillas + liga a la pantalla + liga a la guía
   ├── lo arregla el usuario → "Ve a Ajustes › Bandejas › Correo soporte › Reconectar"
   └── no se encontró / es falla nuestra → caso a soporte con el diagnóstico (D6)
```

Todas las revisiones regresan hallazgos con la misma forma; el modelo solo los cuenta, no inventa causas:

```
{ check: 'channel', target: 'Correo soporte',
  findings: [ { status: 'fail', title: 'El correo se desconectó',
                detail: 'Desde el 19/12 Gmail rechaza la conexión (contraseña cambiada o permiso retirado)',
                action: 'Reconectar', where: 'Ajustes › Bandejas › Correo soporte' } ] }
```

## 7. Memoria de soluciones: lo que se resolvió sirve a los demás

Cada problema que alguien expone queda registrado (**sesión de soporte**) con lo que se revisó y cómo terminó. Cuando
se resuelve, la solución se guarda en una **memoria global** de Kontrolya, sin datos de la empresa, para sugerírsela
al siguiente que tenga lo mismo.

```
 Empresa A: "no me llegan los correos"
   revisión → hallazgo  channel.email.reauthorization_required
   Dali: "Se desconectó; reconéctalo en Ajustes › Bandejas"  →  usuario: «¡Ya quedó!» ✔
                                   │
                                   ▼
             support_solutions  ─ firma: channel | channel.email.reauthorization_required
             (global, sin datos)  pasos: «Reconectar el correo en Ajustes › Bandejas › <tu bandeja>»
                                  le funcionó a: 1 empresa · no le funcionó a: 0
                                   │
 Empresa B: "no recibo correos"    ▼
   revisión → mismo hallazgo  ──► Dali: "A 14 usuarios con este mismo problema les funcionó: …"
                                          → «¿te funcionó?» ✔ / ✘  (cuenta a favor o en contra)
```

- **Firma del problema:** el tema + los códigos de los hallazgos en falla o aviso (ordenados). Son códigos estables
  (`channel.email.reauthorization_required`, `message.meta.131047`, `permission.clients.read_only`…), no el texto del
  usuario: así dos empresas con el mismo problema caen en la misma solución.
- **De dónde sale la solución:**
  - **del catálogo** (el «qué hacer» del hallazgo, texto nuestro) y el usuario confirma que le funcionó → se aprueba
    sola: no lleva datos de nadie;
  - **escrita** (lo que el usuario cuenta que hizo, o lo que soporte anotó al cerrar el caso) → queda **por revisar**
    hasta que un administrador de la cuenta de Kontrolya (dueña de «Guías de Dali») la aprueba o la descarta.
- **Sugerir:** solo soluciones aprobadas, primero la firma exacta y luego las que contienen los mismos códigos;
  ordenadas por «le funcionó» menos «no le funcionó». Dali la dice como «a otros usuarios les funcionó…», después de
  explicar la causa, nunca como sustituto de revisar.
- **Retirar:** si una solución acumula más «no funcionó» que «funcionó», deja de sugerirse sola y se marca para
  revisar.
- **Casos pasados:** un caso de soporte (capa ④ o escalado) que soporte cierra con su nota de solución también
  alimenta la memoria (por revisar).

## 8. Seguridad

```
  ┌ Solo leer ────────── las revisiones nunca cambian nada; arreglar = el usuario en su pantalla
  ├ Sus permisos ─────── Access::Grant de ESA persona en ESA cuenta; lo que no ve, no existe para Dali
  ├ Sin datos de más ─── cuenta y agrupa; nombra a un cliente solo si el usuario lo nombró o es el del error
  ├ Registro de errores  sin contraseñas ni cuerpos completos; 14 días; solo lo ve su dueño (y soporte en un caso)
  ├ Cuenta elegida ───── en el portal vale para esa plática
  └ Bitácora ─────────── cada revisión queda anotada: quién, qué cuenta, qué revisó, cuándo
```

## 9. Decisiones (D1–D11 confirmadas el 22/12/2026; la recomendada en **[negritas]**)

- **D1 · Quién lo usa en el Centro de ayuda.** **[Solo quien tiene sesión en el sistema]** (ya es así) · o también
  con código por correo (*depende de que salgan los correos del sistema; hoy en este servidor no salen*).
- **D2 · Varias empresas.** **[Pregunta de cuál con botones; si tiene una, no pregunta]** · o la última abierta.
- **D3 · Agente que no es administrador.** **[Ve lo mismo que en su pantalla]** · o solo administradores.
- **D4 · Tiempo hacia atrás.** **[7 días; hasta 30 si lo pide]**.
- **D5 · En el panel.** **[En el mismo chat de Dali, sin botón nuevo]** · o un modo «Soporte» aparte.
- **D6 · Escalar.** **[Propone el caso y el usuario confirma; si es falla nuestra (capa ④), lo levanta solo y
  avisa]** · o siempre con confirmación.
- **D7 · Datos de clientes.** **[Cuenta y agrupa; nombra solo al que el usuario nombró o al del error]**.
- **D8 · Modelo.** **[gpt-4o en el portal; el de Dali en el panel]**.
- **D9 · Registro de errores (nuevo).** **[Todos los errores de la API del panel, 14 días, sin cuerpos]** · o solo
  los de guardar (crear/editar).
- **D10 · Probar sin guardar (nuevo).** **[Contactos y organizaciones primero]** · o ninguno (solo el registro).
- **D11 · Capa ④ visible al usuario (nuevo).** **[Sí, en palabras sencillas: «Es una falla de nuestro lado; ya
  avisamos a soporte»]** · o solo se avisa a soporte.
- **D12 · Memoria de soluciones (por confirmar; se construye como se recomienda).** **[Las del catálogo confirmadas por
  el usuario se aprueban solas; las escritas esperan a que un administrador de Kontrolya las apruebe; se retiran solas
  si fallan más de lo que funcionan]** · o todas pasan por aprobación · o ninguna espera aprobación.

## 10. Fases

| Fase | Qué | Cubre |
|---|---|---|
| **F0** | Base: forma común de hallazgos (`Support::Finding`, `Support::Report`), catálogo de errores traducidos (`Support::ErrorCatalog`), **sesión de soporte** = bitácora (`support_sessions`) y **memoria de soluciones** (`support_solutions`: aprender al resolver, sugerir, contar si funcionó, retirar). Sin herramientas para el modelo todavía. | base de todo + §7 |
| **F1** | Capa ③: registro de errores por usuario + lectura para Dali + probar sin guardar (contactos, organizaciones). | «no puedo guardar…», todo lo que deja error |
| **F2** | Capa ②: explicar permisos y módulos en palabras (rol, áreas, solo lo suyo, miembro de bandeja). | «no me deja / no me aparece» |
| **F3** | Capa ① canales: WhatsApp (HealthCheck), correo (+ guardar última lectura y error), Facebook/Instagram/TikTok/Telegram/Line/SMS/chat del sitio/API. | «no recibo / no envía» |
| **F4** | Capa ① mensajes fallidos + traducción de errores de Meta y correo. | «no salen mis mensajes» |
| **F5** | Capa ① agente IA (estado + traza por conversación). | «mi agente no contesta / contesta mal» |
| **F6** | Capa ① campañas (usa F3 y F4). | «mi campaña no envía» |
| **F7** | Capa ④: colas atrasadas, reparto atorado, errores 500 repetidos, proveedores caídos. | «es falla nuestra» |
| **F8** | Dali en el panel: reglas (cuándo revisar, qué capa, preguntar con opciones, nunca inventar causas). | — |
| **F9** | Centro de ayuda: detectar «de mi cuenta», elegir empresa, pasar a soporte con el `Grant`. | — |
| **F10** | Escalar a caso con el diagnóstico (D6). | — |
| **F11** | Pila de preguntas reales (las del soporte diario) y prueba en dev (con OK). | — |
| **F12** | Pantalla «Soluciones» para Kontrolya: aprobar, corregir el texto, descartar y ver cuántas veces funcionó. | §7 |

Orden pensado para que lo más pedido llegue primero: F1–F3 ya contestan la mayoría de los casos del día a día.

## 10.1 Ampliación v1.3 · más revisiones (F13–F18)

Hoy Dali revisa canales, mensajes, agente IA, campañas, permisos, lo que salió en pantalla y fallas nuestras. La
v1.3 cubre el resto del sistema. Cada revisión nueva es **una pieza más** con la misma forma (`Support::Report`): Dali
ya sabe usarlas, preguntar, sugerir soluciones pasadas y levantar el caso, así que no cambia nada de F8–F10.

```
  «no me funciona X»
          │
          ▼
  ┌─────────────── Dali · support_check(checks: [...]) ───────────────┐
  │ YA (F1–F7)                    │ NUEVAS (v1.3)                       │
  │  channel · message · ai_agent │  automation   (F13, requiere guardar)│
  │  campaign · permission        │  knowledge    (F14)                  │
  │  screen · system              │  calendar     (F15)                  │
  │                               │  import       (F16, requiere guardar)│
  │                               │  access       (F17)                  │
  │                               │  module_rules (F18: tickets, embudo, │
  │                               │   llamadas, centro de ayuda,         │
  │                               │   encuestas)                         │
  └───────────────────────────────┴──────────────────────────────────────┘
          │  hallazgos (ok / warn / fail) con «qué hacer»
          ▼
  causa + pasos  ──▶  ¿funcionó? ──sí──▶ memoria de soluciones (§7)
                                 └─no──▶ caso a soporte (F10)
```

**Dos tipos de revisión.** **(A)** El módulo ya guarda su estado: solo se lee. **(B)** Hoy falla sin dejar rastro:
primero hay que empezar a guardar el error (como `Support::ImapStatus` en F3) y después leerlo. Lo de tipo B solo
ve lo que pase **después** de instalarse.

| Fase | Revisión (`check`) | Lo que dice el usuario | Qué revisa | Dato | Tipo |
|---|---|---|---|---|---|
| **F13** | `automation` | «mi automatización no hizo nada» | Si la regla está activa, el evento correcto y la bandeja; **por qué no se cumplió la condición** y qué acción falló, en sus últimas ejecuciones | nuevo: bitácora corta por regla (últimas 20 ejecuciones, 7 días; Redis o tabla, D13) | B |
| **F14** | `knowledge` | «mi agente no sabe lo que le enseñé», «no lee mi Doc / Sheet», «no encuentra el producto» | Fuentes sin procesar o con error (`knowledge_sources.sync_status`), predefinidas sin vectorizar (`canned_responses.embedding_status`), permiso o liga rota de Google Docs/Sheets, conexión al ERP | lo existente + nuevo: último error de Docs/Sheets y de la conexión ERP (`external_db_connection`) | A + B |
| **F15** | `calendar` | «mi tarea agendada no aparece en Google», «no veo el calendario de mi compañero» | `case_meetings.sync_status / sync_error`, token de Google vencido, calendario compartido | existente | A |
| **F16** | `import` | «subí mi Excel y no entraron todos» | Qué filas se rechazaron y por qué (contactos, cobranza, demo) | nuevo: guardar filas rechazadas con su motivo en cada importación (`data_imports`, `receivable_imports`, `demo_imports`) | B |
| **F17** | `access` | «mi compañero no recibió la invitación / no puede entrar», «no me llegan los avisos» | Invitación sin confirmar, cuenta suspendida, rol, preferencias de notificación, correos del sistema (F7) | existente | A |
| **F18** | `module_rules` | «el caso no se asignó / no me avisó del vencimiento», «la conversación no pasó a la columna», «no me entra la llamada», «mi artículo no aparece», «no se mandó la encuesta» | Reglas de cada módulo en palabras: asignación y SLA de Tickets, regla del embudo de Oportunidades, llamadas activadas en Meta, artículo en borrador / sin categoría / otro idioma, disparador de encuesta | existente | A |

Además, en todas: **archivos y espacio** («no puedo subir el archivo») con `UploadRules` y `StorageUsage`, y
**plantillas de WhatsApp** («no se aprueba») con el motivo de Meta; entran en F14 y F3 respectivamente.

**Orden recomendado** (lo más preguntado primero): F13 → F14 → F15 → F16 → F17 → F18. Cada una con su OK, como F0–F10.

**Decisiones nuevas (por confirmar)**

- **D13 · Bitácora de automatizaciones.** **[Redis con caducidad de 7 días, últimas 20 por regla]**, como el estado
  del buzón de F3; o tabla en Postgres si se quiere historial largo.
- **D14 · Importaciones.** **[Guardar solo las filas rechazadas y su motivo (máx. 500 por importación)]**; o guardar
  todas las filas.
- **D15 · Conexión ERP.** **[Solo leer el último error guardado al consultar]**; o que Dali haga una consulta de
  prueba en vivo (más preciso, pero toca la base del cliente).
- **D16 · ¿Dali arregla?** Hoy Dali **explica y guía**; no cambia nada en la cuenta. **[Más adelante, y solo arreglos
  seguros con botón y confirmación]**: reintentar un mensaje fallido, reiniciar la cola de reparto, volver a procesar
  una fuente de conocimiento. Nunca cambiar permisos, borrar ni tocar dinero.

**Riesgos nuevos**

- **Tipo B no ve el pasado:** lo de antes de instalarse no tiene rastro; Dali lo dice y no adivina.
- **Bitácoras que crecen:** caducidad y topes fijos (D13, D14).
- **Más funciones para el modelo:** se siguen agrupando en `support_check(checks: [...])`, no una función por módulo,
  para no confundir al modelo.

## 10.2 Ampliación v1.4 · D16 «Dali arregla» (F19–F23) — solo plan

Hasta la v1.3 Dali **explica y guía**: cada hallazgo dice dónde y cómo arreglarlo, y el usuario lo hace en su pantalla.
La v1.4 agrega, **solo para arreglos seguros**, un botón «Arreglar» con confirmación. El modelo **nunca** arregla: no
tiene una función para escribir. El arreglo lo propone la revisión (código, no IA), el usuario lo confirma con un clic
y el servidor lo vuelve a validar antes de aplicarlo.

### Cómo funciona

```
  revisión (Support::Checks::*)                      el usuario
  ┌──────────────────────────────┐
  │ hallazgo  + fix: { clave,    │   Dali escribe      ┌───────────────────────────────┐
  │             datos }          │ ───────────────▶    │ «La regla X asigna a un equipo │
  └──────────────┬───────────────┘                     │  que ya no existe»             │
                 │ el servidor guarda el arreglo       │        [ Arreglar ]            │
                 │ pendiente: ficha de un solo uso     └───────────────┬───────────────┘
                 │ (Redis, 10 min, ligada a persona,                   │ clic
                 │  cuenta y sesión de soporte)                        ▼
                 ▼                                      ┌───────────────────────────────┐
  POST …/support_fixes/:ficha  ◀──── confirmar ──────  │ Esto va a cambiar:             │
                 │                                      │  regla «X»: equipo → «Ventas»  │
                 ▼                                      │  [Cancelar]   [Sí, arreglar]   │
  1. ¿sigue teniendo permiso? (el mismo de la pantalla) └───────────────────────────────┘
  2. ¿el problema sigue ahí? (se vuelve a revisar)
  3. aplicar (una transacción) y guardar el «antes» para deshacer
  4. volver a correr la revisión → «Listo: ya no sale el problema»
  5. bitácora (support_fix_logs) + nota en la sesión + memoria de soluciones
```

- **Ficha de un solo uso:** el botón no lleva qué cambiar; lleva una ficha. Lo que se aplica es lo que el servidor
  guardó al revisar, así nadie puede mandar otro cambio con el mismo botón.
- **Se vuelve a validar:** si en esos minutos alguien ya lo arregló o le quitaron el permiso, no se aplica y se dice.
- **Confirmación con el cambio exacto:** qué se va a cambiar, en qué, y si se puede deshacer.
- **Con los componentes nativos:** el botón en `AssistantChat.vue` (junto a las sugerencias) y la confirmación con el
  modal de confirmación del sistema.

### Catálogo de arreglos

Salen de lo que ya encuentran las revisiones. «Deshacer» = se guarda el valor anterior.

```
  Lote 1 · un clic, sin elegir nada                       quién                     deshacer
  ───────────────────────────────────────────────────────────────────────────────────────────
  A1 Reenviar la invitación a un compañero (F17)          Administrador             —  (inocuo)
     (si los correos del sistema están caídos, el botón no sale: no llegaría)
  A2 Reintentar un mensaje que falló (F4)                 quien ve la conversación  —  (lo manda)
     (muestra el texto y a quién; solo mensajes que el equipo ya escribió)
  A3 Volver a sincronizar una fuente de conocimiento (F14) Agentes IA               —  (inocuo)
     y reintentar las respuestas predefinidas con falla
  A4 Reiniciar la cola de reparto de una bandeja (F7)     Administrador             —  (inocuo)
  A5 Activar la encuesta CSAT de una bandeja (F18)        Administrador             sí, 24 h
  A6 Encender tus propios avisos por correo apagados (F17) tú (son tuyos)           sí, 24 h

  Lote 2 · hay que elegir algo (botones con opciones, como F9)
  ───────────────────────────────────────────────────────────────────────────────────────────
  B1 Regla de Tickets con persona / equipo que ya no existe (F18):   Administrador   sí, 24 h
     «¿A quién asigna ahora?» → lista de equipos / personas de la cuenta
  B2 Agregar una bandeja a la entrada de un embudo (F18):            Administrador  sí, 24 h
     «¿A qué embudo?» → embudos con Movimiento automático
  B3 Publicar un artículo en borrador (F18):                          quien edita    sí, 24 h
     muestra título y portal; lo publica a la vista de todos
```

**Nunca se arregla con un botón** (se explica, como hoy):
- permisos, roles y quién está en qué bandeja (p. ej. «a ti no te suena: no estás en esa bandeja»);
- borrar cualquier cosa;
- dinero: cobranza, precios, facturas, licencias;
- lo que va a Meta, Google u otro servicio (activar llamadas, reconectar Google, plantillas): se manda a su pantalla;
- mandarle algo nuevo a un cliente (A2 solo reintenta lo que el equipo ya escribió).

### Seguridad (se suma a §8)

```
  ┌ El modelo no escribe ─── no hay función de arreglo para la IA; solo la revisión propone
  ├ Ficha de un solo uso ─── 10 min, ligada a persona + cuenta + sesión; se gasta al usarla
  ├ Mismo permiso ────────── el de la pantalla donde se arreglaría a mano (Access::Grant)
  ├ Se vuelve a revisar ──── si ya no está el problema, no se toca nada
  ├ Una transacción ──────── o se aplica todo o nada
  ├ Deshacer ─────────────── los reversibles, 24 h, con el valor de antes
  └ Bitácora ─────────────── quién, cuándo, qué cambió (antes → después), desde dónde (panel / portal)
```

### Decisiones D16a–D16f (la recomendada en **[negritas]**)

- **D16a · Primer lote.** **[Lote 1 (A1–A6) primero; el lote 2 después]**; o los dos juntos.
- **D16b · Dónde sale el botón.** **[Solo en el panel del sistema al principio]**; después en el chat del Centro de
  ayuda (ese chat ya exige sesión, pero es el lugar más expuesto).
- **D16c · Deshacer.** **[Botón «Deshacer» 24 h en los reversibles]**; o solo dejarlo en la bitácora.
- **D16d · Quién arregla.** **[El mismo permiso que pide la pantalla donde se haría a mano]**; o solo Administradores.
- **D16e · Bitácora.** **[Tabla `support_fix_logs` (persona, cuenta, arreglo, antes, después, sesión, deshecho); se
  ve en la sesión y en «Soluciones» para los revisores de Dali]**; o solo en el registro del servidor.
- **D16f · Memoria de soluciones.** **[Un arreglo que funcionó (la revisión ya no sale) cuenta como solución
  aprobada para ese hallazgo]**; o que lo apruebe un revisor como las demás.

### Fases

| Fase | Qué | Depende de |
|------|-----|-----------|
| **F19** | Mecanismo: `fix` en `Support::Finding`, `Support::Fixes` (registro de arreglos: permiso, vista previa, aplicar, deshacer), ficha en Redis, `POST …/support_fixes/:ficha`, tabla `support_fix_logs`, botón + confirmación en el panel | D16b, D16d, D16e |
| **F20** | Lote 1: A1–A6, cada uno con su prueba (permiso, ya arreglado, aplica, vuelve a revisar) | D16a |
| **F21** | Deshacer (24 h) y la bitácora en «Soluciones»; memoria de soluciones | D16c, D16f |
| **F22** | Lote 2: B1–B3 con opciones para elegir | D16a |
| **F23** | El botón en el chat del Centro de ayuda | D16b |

Cada fase, como las anteriores: con su OK, sus pruebas, prueba de solo lectura en dev y su registro en este .md. La
primera vez que un arreglo escriba en la base de dev, se pide OK antes.

## 11. Riesgos

- **El modelo inventa la causa.** Solo cuenta hallazgos; sin hallazgo dice «no encontré la causa» y ofrece el caso.
- **Errores sin traducir.** Catálogo con los más comunes; lo desconocido se muestra tal cual y se anota.
- **Ruido en el registro de errores.** Se guardan solo respuestas de error de la API del panel, agrupadas por
  pantalla y acción; 14 días.
- **Costo.** Una o dos llamadas más al modelo por revisión; las revisiones son consultas locales salvo WhatsApp
  (pregunta a Meta).
- **Correos del sistema** (solo si D1 incluye código por correo).
- **Memoria con soluciones malas.** Solo se sugieren aprobadas; se cuentan los «no funcionó»; se retiran solas.

## 12. Bitácora

- 22/12/2026 · v1.0: plan inicial (campañas, mensajes, canales, agente IA).
- 22/12/2026 · v1.1: 4 capas (tema, permisos, lo que salió en pantalla, falla nuestra) y tabla de cobertura del
  soporte diario; nuevo registro de errores por usuario y «probar sin guardar»; todos los canales; traza del agente
  IA; D9–D11 nuevas; fases reordenadas (F0–F11).
- 22/12/2026 · v1.2: D1–D11 confirmadas. Nuevo §7 «Memoria de soluciones» (pedido del usuario: lo que se resuelve
  debe servir para sugerir la solución a otros; casos pasados y cómo se resolvieron), D12 y F12. F0 incluye la base.
- 22/12/2026 · v1.3: §10.1 «Más revisiones» (pedido del usuario: diagnóstico para todas las funcionalidades):
  automatizaciones (F13), conocimiento del agente (F14), agenda y Google (F15), importaciones (F16), acceso y avisos
  (F17) y reglas de los módulos (F18); dos tipos de revisión (ya guardan estado / hay que empezar a guardar);
  D13–D16 por confirmar, incluida D16 «¿Dali arregla?». F11 sigue antes que F13.
- 22/12/2026 · v1.4: F13–F18 hechas. §10.2 plan de D16 «Dali arregla» (pedido del usuario): botón «Arreglar» con
  confirmación solo para arreglos seguros, sin que la IA escriba; catálogo (lote 1 A1–A6, lote 2 B1–B3, lo que nunca),
  D16a–D16f por confirmar y fases F19–F23.

### F0 · Base y memoria de soluciones (22/12/2026) — hecha

**Qué se hizo**
- `Support::Finding`: un hallazgo con código estable (`tema.algo.detalle`), estado `ok | warn | fail | unknown`,
  título y, opcionales, por qué (`detail`), qué hacer (`action`) y dónde (`where`). Rechaza códigos, estados o datos
  inventados.
- `Support::Report`: el resultado de una revisión (`check` = uno de los temas `channel message campaign ai_agent
  account permission screen system`, `target`, hallazgos); su estado es el peor; `problem_codes` = la firma.
- `Support::ErrorCatalog` + `config/support/error_catalog.yml`: el error del proveedor → hallazgo en palabras
  sencillas con qué hacer. Arranca con los de WhatsApp Cloud más comunes (131047 fuera de 24 h, 131026 no se pudo
  entregar, 132001/132000 plantilla, 131056/130429 límites, 131049 Meta no lo entregó, 190 token vencido, 131042
  pago, 131031 cuenta restringida, 368 bloqueo temporal). Lo que no conoce sale con el texto del proveedor.
- Tablas `support_sessions` (bitácora: problema, tema, revisiones, hallazgos, sugeridas, cómo terminó, caso) y
  `support_solutions` (memoria global: firma, códigos, título, pasos, origen, estado, funcionó / no funcionó,
  empresas que la confirmaron, quién la revisó). Índice único: una sola solución de catálogo por firma.
- `SupportSession`: `open!`, `record!(report)`, `suggestions`, `resolve!(finding_code: | solution: | note:)`,
  `solution_failed!`, `unresolved!`, `escalate!`.
- `Support::Solutions`: sugerir (aprobadas del tema cuyos códigos están todos en el problema; primero la firma
  exacta, luego la que más funcionó), aprender del «qué hacer» (aprobada sola) y de lo escrito (por revisar).
- `SupportSolution`: contar si funcionó; se retira sola (`review`) con 2+ fallas y más fallas que aciertos;
  `approve!` / `discard!` solo por un administrador de la cuenta dueña de «Guías de Dali».

**Cómo funciona (ejemplo)**
```
 Empresa A: revisión → channel.email.reauthorization_required (fail, «Reconecta el correo.»)
            «¡ya quedó!» → resolve!(finding_code:) → solución de catálogo APROBADA, funcionó 1
 Empresa B: misma revisión → suggestions → [esa solución] → «¿te funcionó?» → funcionó 2 · 2 empresas
 Empresa C: le cuenta a Dali lo que hizo → resolve!(note:) → solución ESCRITA por revisar (no se sugiere aún)
```

**Pruebas:** `spec/services/support/report_spec.rb` (4) y `spec/models/support_session_spec.rb` (7): 11, 0 fallas.

**Todavía no:** ninguna revisión real (F1–F7) ni herramientas para Dali (F8/F9); por eso aún no se le puede pedir
nada al Asistente.

### F1 · Capa ③: lo que le salió en pantalla + probar sin guardar (22/12/2026) — hecha

**Qué se hizo**
- Tabla `support_error_events` (cuenta, persona, método, recurso, acción, estado, **motivo**, mensaje, campos,
  pantalla, registro, veces, última vez). Nunca guarda lo que se envió.
- `SupportErrorCapture` (en `Api::V1::Accounts::BaseController`, toda la API del panel): al terminar cada petición con
  error (≥ 400) guarda el error si hay un usuario de la cuenta (`@current_account_user`, porque `Current` ya se limpió).
  En «no se guardó» toma el motivo EXACTO del modelo (`errors.details`: `email_taken`, `phone_number_invalid`,
  `name_blank`…) en lugar del texto traducido; si no, por estado (`not_allowed` = 401 con sesión, `area_denied`,
  `not_found`, `conflict`, `payment_required`, `rejected`, `server_error`). La pantalla sale del Referer (solo la
  ruta). El mismo error en 10 minutos suma en `occurrences`. Si guardar falla, la petición sigue igual.
- `Support::Checks::ScreenErrors` (revisión `screen`): un hallazgo por error distinto, el más nuevo primero, con qué
  intentaba («No se pudo crear el contacto»), lo que vio, cuántas veces y cuándo (en la zona de Dali), desde qué
  pantalla y qué hacer. Código estable: `screen.<recurso>.<acción>.<motivo>`. Solo los de esa persona, 7 días (≤ 30).
- `Support::Checks::TryRecord` (D10, probar sin guardar): contacto u organización, nuevo o editando; primero el
  permiso (sin Clientes / solo ver), luego las mismas reglas del sistema sin guardar; si el correo, teléfono, RFC o
  nombre ya los tiene otro registro, dice cuál **solo si la persona lo puede ver**. Mismos códigos que la pantalla.
- Textos en `config/support/screen_errors.yml` (acciones, pistas por recurso y motivo, genéricas por motivo y tipo).
- `Support::ErrorEventsCleanupJob` cada noche (9:30 UTC): borra lo de más de 14 días.

**Cómo funciona (ejemplo)**
```
 Agente: guarda un contacto con juan@cliente.com → 422 → support_error_events: contacts.create.email_taken
 Agente a Dali: "no puedo guardar un contacto"
   ScreenErrors → «No se pudo crear el contacto · Correo ya está en uso · 2 veces, la última el 22/12 a las 10:31»
                  qué hacer: «Ese correo ya está en otro contacto. Búscalo con la lupa y actualízalo…»
   TryRecord(email: juan@cliente.com) → «Lo tiene «Juan Pérez» (#123)»  (o «un registro que no tienes a la vista»)
   «¡ya quedó!» → la memoria aprende screen.contacts.create.email_taken para la siguiente empresa
```

**Pruebas:** `support_error_capture_spec.rb` (4), `screen_errors_spec.rb` (2), `try_record_spec.rb` (5),
`error_events_cleanup_job_spec.rb` (1) + F0: 23, 0 fallas. Contactos, bandejas, conversaciones y responsable: 177,
1 falla que ya existía sin este cambio (`conversations_controller_spec.rb:48`, conteo de no atendidas).

**Todavía no:** Dali aún no tiene estas revisiones como herramientas (F8/F9).

### F2 · Capa ②: los permisos en palabras (22/12/2026) — hecha

**Qué se hizo**
- `Support::Checks::Permissions` (revisión `permission`). Siempre: su rol («Tu rol es «Vendedor»» + lo que hace ese
  rol), el resumen de TODAS sus áreas con su nivel («Conversaciones: Solo lo suyo · Servicio: No entra…») y lo que su
  rol no le deja hacer, y los módulos apagados de la empresa. El resumen sale como «ok»: informa, no es falla (un
  Vendedor con «Solo lo suyo» está bien configurado).
- Lo que se pregunta sale como problema si no lo tiene, con a qué Administrador pedírselo (sus nombres) y dónde se
  cambia:
  - `area:` → `permission.<área>.no_access` (no entra) · `.read_only` (ve todo sin cambiar) · `.own_only` (aviso: qué
    ve con «Solo lo suyo»; en Conversaciones, si tampoco puede tomar las que no tienen dueño) · `.all` (ok: la causa es
    otra).
  - `action:` → `permission.action.<acción>.denied` (Asignar a otra persona, Borrar, Exportar, Ver montos…).
  - `inbox_id:` → `permission.inbox.not_member` («por eso no ves sus conversaciones»; dónde agregarlo) o `member`.
  - `module_key:` → `module.<clave>.off` (apagado para todos; «préndelo tú» al Administrador, «solo un
    Administrador lo puede prender» a los demás).
- Los nombres (roles, áreas, niveles, acciones) se leen del MISMO archivo de textos del panel
  (`agentMgmt.json › ACCESS_ROLES`): Dali dice exactamente lo que el usuario ve en «Configuración › Roles». Lo propio
  del soporte está en `config/support/permissions.yml`.

**Cómo funciona (ejemplo)**
```
 Vendedor: "no veo las conversaciones de la bandeja de Ventas"
   Permissions(area: 'conversations', inbox_id: 4)
     · Tu rol es «Vendedor»
     · ⚠ En Conversaciones ves solo lo tuyo: solo las asignadas a ti (y aquellas en las que participas)
     · ✘ No estás en la bandeja «WhatsApp Ventas»: por eso no ves sus conversaciones
         → pídele a un Administrador (Ana Jefa) que te agregue · Configuración › Bandejas de Entrada › … › Colaboradores
```

**Pruebas:** `permissions_spec.rb` (7) con roles reales (Administrador, Vendedor, Supervisor). Todo el agente de
soporte: 30, 0 fallas.

### F3 · Capa ①: canales (22/12/2026) — hecha

**Hallazgo:** cuando la contraseña de un buzón IMAP (no Gmail/Microsoft) deja de servir, `Inboxes::FetchImapEmailsJob`
solo lo escribe en el log: no cuenta el error ni pide reconectar (igual en la 4.5 original). El correo deja de llegar
sin aviso. No se cambió ese comportamiento; ahora queda registrado y Dali lo explica.

**Qué se hizo**
- `Support::ImapStatus` (Redis, 30 días): la última lectura del buzón (`ok`, correos leídos) y el último error con su
  tipo (`auth` contraseña rechazada · `connection` · `ssl` · `other`), desde cuándo falla y la última lectura buena.
  Se llena desde `Inboxes::FetchImapEmailsJob` (lectura con candado sacada a `fetch_with_lock`; nada más cambió).
- `Support::Checks::Channels` (revisión `channel`), solo con las bandejas que la persona ve (Administrador: todas;
  los demás: donde es colaborador):
  - **De un vistazo** (`call` sin bandeja): una línea por bandeja con su peor estado y sus problemas o su última
    actividad. No le pregunta nada a Meta.
  - **A fondo** (`inbox_id:`):
    - tipo y proveedor;
    - desconectada (`reauthorization_required`, con cómo reconectar) o con errores de conexión recientes;
    - último mensaje recibido y enviado (por las 30 conversaciones más recientes, sin recorrer toda la tabla);
    - sin mensajes entrantes en 3 días (aviso; no en chat del sitio, API ni interno);
    - mensajes que no salieron en N días (el detalle es F4);
    - correo: lectura buena / atrasada (> 30 min) / sin registro / el error con qué hacer, o «solo recibe lo que se
      reenvía a …»;
    - WhatsApp Cloud: el Diagnóstico completo con Meta (`Whatsapp::HealthCheckService`), cada revisión con su qué hacer.
- Textos en `config/support/channels.yml`. Códigos `channel.<tipo>.<revisión>` (p. ej. `channel.email.imap_auth`,
  `channel.whatsapp.webhook`, `channel.facebook_page.reauthorization_required`).

**Cómo funciona (ejemplo)**
```
 "no me llegan los correos"
   Channels(inbox_id: Correo soporte)
     ✘ No puede entrar a tu buzón: el usuario o la contraseña fueron rechazados
         [AUTHENTICATIONFAILED] · falla desde el 19/12 a las 08:14 · última lectura buena: 19/12 a las 08:13
         → En Gmail u Outlook con verificación en dos pasos usa una contraseña de aplicación
         (Configuración › Bandejas de Entrada › «Correo soporte» › Configuración › IMAP)
     ⚠ No ha llegado nada desde el 19/12 a las 08:10
```

**Pruebas:** `channels_spec.rb` (7: contraseña rechazada, lectura buena/atrasada/sin registro/reenvío, desconectada +
silencio + fallidos, chat del sitio, de un vistazo con permisos, WhatsApp Cloud a fondo, registro desde el job). Con
las del lector de correo originales y todo el agente de soporte: 48, 0 fallas.

### F4 · Capa ①: mensajes que no salieron (22/12/2026) — hecha

**Antes de escribir:** en dev no hay ni un mensaje fallido (0 con `external_error`), así que los formatos salieron
del código de cada canal:

| Canal | Cómo guarda el error |
|---|---|
| WhatsApp (Cloud y los demás) | `131047: Re-engagement message` (aviso de Meta) o el JSON de Meta `{"error":{"code":190,…}}` |
| Facebook / Instagram / SMS / Twilio | `código - mensaje` |
| Telegram | `código, descripción` (403 cubre bloqueado, desactivado… → se distingue por el texto) |
| LINE / TikTok / correo | el texto del error tal cual |

**Qué se hizo**
- `Support::ErrorCatalog` ahora entiende todos esos formatos:
  - WhatsApp usa el `Whatsapp::ErrorTranslator` que ya existía (ahora también devuelve `title`, lo que dijo Meta).
  - Si el código de Meta no está en el catálogo, sirve el texto por grupo del traductor (plantilla, pago…).
  - `patterns` traduce por el texto cuando el código solo no basta (ventana de 24 h en Facebook e Instagram; Telegram
    bloqueado, desactivado, chat no encontrado o token).
  - Catálogo nuevo para Facebook (551, 190, 230), Instagram (190, 551), Telegram y Twilio (21211, 21610, 21408,
    30003, 30005, 30006, 30007, 63016).
  - Lo desconocido sale con el texto del proveedor (`message.<proveedor>.<código|unknown>`).
- `Support::Checks::Messages` (revisión `message`): `call(days:, inbox_id:, contact_id:, conversation_id:)`.
  - Junta los mensajes que no salieron por motivo, el más repetido primero (hasta 8 motivos, mira los últimos 500).
  - Cada motivo dice cuántos, el último, en qué bandejas y en qué conversaciones (sus números #), con qué hacer.
  - Avisa de los mensajes de WhatsApp que se quedaron «enviándose» más de 15 minutos (no salieron ni dieron error:
    suele ser falla nuestra, lo que alimenta la capa ④).
  - Solo lo que la persona ve: las bandejas donde está y las conversaciones de su rol (`grant.conversations`). No
    cuenta notas privadas. D7: no nombra clientes; si pregunta por uno, se filtra por él (`contact_id`, como lo ve).
  - Busca por el índice cuenta + fecha.

**Cómo funciona (ejemplo)**
```
 "no salen mis mensajes de WhatsApp"
   Messages(inbox_id: Ventas)
     ✘ Pasaron más de 24 horas desde el último mensaje del cliente
         3 mensajes, el último el 21/12 a las 10:05 · en «Ventas» · conversaciones #12, #15
         → Para retomar la conversación, envía una plantilla aprobada.
     ✘ La conexión con WhatsApp venció (190)  → Reconecta…
     ⚠ 2 mensajes se quedaron «enviándose»     → Si siguen así, levanta un caso
```

**Pruebas**
- `messages_spec.rb` (4): agrupar por motivo, Telegram por texto, filtrar por conversación y bandeja, «enviándose» y
  nada, permisos, días y notas privadas.
- `report_spec.rb`: catálogo de los 5 proveedores.
- Con canales, permisos, pantalla, el traductor y el diagnóstico de WhatsApp y el lector de correo: 65, 0 fallas.

### F5 · Capa ①: agente IA (22/12/2026) — hecha

**Qué se hizo.** Se revisa lo mismo que decide si la IA contesta: `Message#analyze_for_active_trackings`, el
coordinador 1.0 (`ContactTrackingResponseAnalyzerJob`) y `Motor2` / `Motor2::InboxRouter`.

- `Support::AiAccountStatus`: ¿la cuenta tiene IA?
  - Primero la falla guardada de OpenAI (`Kontrolya::AiHealth`): sin saldo, llave mala o falla de la IA de Kontrolya
    (esta última no es culpa del cliente → caso).
  - Si no hay falla, de dónde sale la IA (`Kontrolya::AiCourtesy`): su OpenAI; cortesía con días restantes (aviso con
    3 o menos) y tope diario; cortesía terminada; o sin IA.
- `Support::AiAttendance`: quién atiende una bandeja.
  - 2.0: el agente prendido en `attend_inbox_ids`.
  - 1.0: las automatizaciones activas con «asignar seguimiento» cuya condición de bandeja la incluye (sin condición,
    valen para todas; respeta «no es igual a»).
- `Support::Checks::AiAgent` (revisión `ai_agent`):
  - **Sin nada:** la IA de la cuenta + quién atiende cada bandeja que la persona ve.
  - **`inbox_id:`:** los agentes de esa bandeja; si tienen `<PENDIENTE:>` sin llenar, no contestan (con qué falta y
    dónde se llena).
  - **`conversation_id:`** (el número #):
    - lo que calla a la IA en toda la conversación: campaña pausada o terminada con la IA apagada; el cliente pidió no
      ser contactado; un vendedor ya la atendió;
    - si no, quién la atiende: el seguimiento (2.0 en pausa = la atiende una persona; terminado: se completó, se
      canceló o falló; `<PENDIENTE:>`); o el agente 2.0 de la bandeja (si una persona del equipo ya escribió, se hace
      a un lado); o nadie («no tiene un agente IA», con cómo arreglarlo);
    - el último mensaje del cliente: la respuesta de la IA con su traza (`AgentTester::Trace`, 8 renglones), o «no
      tuvo respuesta» (pasados 3 min; si todo lo demás está bien, apunta a falla nuestra → capa ④).
  - Solo bandejas y conversaciones que la persona ve.

**Prueba en dev (solo lectura, cuenta de la bandeja «Develop»):** la bandeja «Develop» → «se asigna con una
automatización «PRUEBA Flyer correo…»»; la conversación #648 → el seguimiento «PRUEBA Variables…» ya terminó (se
completó) y la IA contestó el 26/10; el vistazo lista las 8 bandejas con su agente o «ningún agente».

**Pendiente conocido:** en el 1.0, con el seguimiento terminado puede contestar BotSeller si está configurado; la
revisión no lo menciona (BotSeller está fuera del agente de soporte por ahora).

**Pruebas:** `ai_agent_spec.rb` (8: sin saldo, cortesía terminada, sin agente, quién atiende (2.0 y automatización),
`<PENDIENTE:>`, campaña / pausa / terminado, última respuesta con traza o sin respuesta, permisos). Con todo el agente
de soporte: 59, 0 fallas.

### F6 · Capa ①: campañas (22/12/2026) — hecha

**Qué se hizo.** `Support::Checks::Campaigns` (revisión `campaign`), para las campañas de Agentes IA
(`TrackingCampaign`, motores 1.0 y 2.0). Solo con permiso de «Campañas», igual que la pantalla.

- **De un vistazo** (`call`): las vivas y las que cambiaron en 30 días (hasta 10), cada una con su peor estado y sus
  3 primeros problemas.
- **A fondo** (`campaign_id:` o `name:`, por parte del nombre):
  - **estado:**
    - guardada sin lanzar (no inscribe ni envía);
    - programada (desde cuándo);
    - pausada sola por un error, con el error y qué hacer (`paused_reason`: Meta o rebote de correos);
    - pausada a mano (no envía y la IA tampoco contesta);
    - terminada;
    - la ventana ya cerró (`ends_at`) y sigue en curso;
  - **bandeja:** los problemas de `Support::Checks::Channels` (desconectada, buzón, Meta), sin los de silencio;
  - **plantillas de WhatsApp** de cada intento (1.0: `tracking_template.whatsapp_templates`; 2.0:
    `touches['templates']`): la que ya no existe en Meta o no está aprobada (rechazada, pausada…);
  - **inscritos y omitidos** por motivo, con las mismas palabras de la pantalla (`CAMPAIGNS2.RESULTS.SKIPPED`):
    - aviso: sin teléfono o correo, fuera de la ventana, tope del día, correo inválido, campaña cerrada;
    - lo esperado: ya estaban, dados de baja, uso interno…;
    - «no ha inscrito a nadie», y si es continua, que ninguna automatización la alimentó;
  - **envíos** (`TrackingCampaigns::DeliveryStats`): entregados, enviados, reintentando, fallaron; cada motivo de falla
    traducido con `Support::ErrorCatalog` y cuántos contactos;
  - **los que esperan turno:** cuántos y cuándo sale el siguiente (con la nota del horario de la bandeja).

**Error encontrado al probar en dev:** `DeliveryStats` cuenta con `Hash.new(0)`, así que sin fallas
`failure_reasons` vale 0 y no una lista; la revisión tronaba. Se corrigió y se agregó la prueba con `DeliveryStats`
real.

**Prueba en dev (solo lectura):** las 2 campañas de la cuenta 2 (correo): en curso, inscritos 3, enviados 3 y 4, sin
problemas.

**Pruebas:** `campaigns_spec.rb` (7: pausada por error, guardada / ventana / pausa a mano, plantilla que no existe,
inscritos y omitidos y turno, fallas traducidas, envíos reales sin fallas, vistazo y permiso). Todo el agente de
soporte: 66, 0 fallas.

### F7 · Capa ④: ¿es falla nuestra? (22/12/2026) — hecha

**Qué se hizo.** `Support::Checks::System` (revisión `system`, `call(inbox_id:, hours: 24)`). Cada falla nuestra
dice «No es algo que tú hayas hecho: lo revisamos nosotros. Si te urge, levanta un caso a soporte» (D11). El caso
automático es F10.

- **Colas de trabajo (Sidekiq):**
  - detenido del todo → no salen mensajes, no contesta la IA, no corren campañas;
  - una cola con trabajo que ningún proceso atiende;
  - atrasada > 5 min (aviso) o > 15 min (falla), dicho por lo que espera ahí (`QUEUES`: mensajes, respuestas de la
    IA, campañas, correos del sistema…) y «sí se guardó; va a salir con retraso».
- **Errores del servidor que se repiten:** 500 de la cuenta (capa ③, `SupportErrorEvent`) con 3 o más en el periodo,
  en palabras («al crear el contacto»), y si también les pasa a otras empresas (sin decir cuáles).
- **Reparto automático** (bandejas con auto-asignación que la persona ve):
  - cola de turnos en Redis que no coincide con los colaboradores (el desajuste de `project_inbox_round_robin_desync`);
  - conversaciones abiertas sin asignar (más de 10 min). Las de la IA no cuentan, porque se reparten cuando la IA las
    entrega;
  - si nadie de la bandeja está en línea, se dice que es por eso (no es falla nuestra), con qué hacer.
- **Correos del sistema:** con `sendmail` y sin el programa, avisos, invitaciones y «olvidé mi contraseña» no
  salen (las bandejas de correo no se afectan).
- **IA de Kontrolya caída** (`AiHealth` = `platform`).
- Sin problemas: «No vemos fallas del sistema».

**Prueba en dev (solo lectura, cuenta 2):** sale `system.mail.not_configured`, lo mismo que se sabía de
`diag/revision_correos`. Colas, reparto y errores del servidor, sin problemas.

**Pruebas:** `system_spec.rb` (6: sin fallas, detenido, atrasada / sin atender, error repetido en otras empresas,
reparto, correos del sistema). Nueva fábrica `support_error_event_row`. Todo el agente de soporte: 72, 0 fallas.

### F8 · Dali en el panel: herramientas y reglas (22/12/2026) — hecha

**Qué se hizo**
- `Assistant::SupportTools` + `Assistant::SupportToolDefinitions`. Se llaman como las de navegación
  (`Tools#call` → `public_send`) y devuelven `{ result:, suggestions: }`.
  - `support_check(checks: [channel message ai_agent campaign permission screen system], problem, session_id,
    inbox (nombre o id), conversation (#), campaign (nombre o id), contact_id, area, action, module, days)`:
    - corre las revisiones pedidas; una que se niega (sin permiso, bandeja que no es suya) sale como `error` y no tumba
      a las demás;
    - las guarda en la `SupportSession` (nueva con lo que escribió, o la misma con `session_id`);
    - trae `past_solutions` (lo que a otras empresas les funcionó);
    - de un vistazo con problemas, sugiere para tocar «Revisa a fondo «Ventas»» (hasta 3).
  - `support_try_record(kind, fields, id)`: probar a guardar sin guardar (F1).
  - `support_close(session_id, outcome)`:
    - `worked` aprende: `solution_id` de una sugerida → +1; `finding_code` → solución de catálogo aprobada; `note` →
      escrita, por revisar;
    - `not_worked` → −1 a la sugerida (la revisión sigue abierta);
    - `gave_up` → sin resolver.
- **Reglas** (`Assistant::PromptRules::SUPPORT`, antes de las de guías):
  - qué checks según lo que cuenta;
  - sin objetivo, primero el vistazo y luego preguntar con las opciones que salieron;
  - contestar solo con lo que trajo la revisión (causa → qué hacer → dónde), nunca inventar;
  - decir claro cuando es falla nuestra;
  - ofrecer primero las soluciones pasadas;
  - no nombrar clientes ni empresas;
  - al final preguntar si quedó y cerrar.
- **Guías vs. soporte:** `Assistant::SupportTools.problem?` reconoce «no llega / no sale / no contesta / no me deja /
  no aparece / me salió un error / falla». Con eso, `GuideTools.how_to?` ya no obliga a buscar guías («¿por qué no me
  deja exportar?» ahora se revisa con permisos, como dice §2). Se quitó «¿por qué no me deja…?» de la sección de guías
  del prompt y se actualizó su prueba.

**Defecto de F0 corregido:** `SupportSession#suggestions` buscaba soluciones solo con el tema de la primera revisión.
Ahora busca por cada revisión con problemas (su tema y sus códigos): quien empezó por «pantalla» y resultó ser su
canal también recibe lo que funcionó con ese canal.

**Pruebas:** `support_tools_spec.rb` (6: está en las funciones y no fuerza guías, sesión nueva y reusada con bandeja por
nombre y sugerencias, revisión que se niega, aprender y sugerir a otra empresa, sugerida que no sirvió y dejarlo,
probar sin guardar). Todas las de Dali y del agente de soporte: 297, 0 fallas.

**Ya fallaba antes (no es de F8):** `assistant_portal_spec.rb:19` espera los atajos sin `my_analysis` (otra rama
agregó ese atajo).

**Sin probar con la IA real** (gastaría OpenAI de la cuenta): falta ver a Dali elegir los checks y contestar con un
problema de verdad. Se propone hacerlo en F11 con OK.

### F9 · Centro de ayuda: soporte en el chat de las Guías de Dali (22/12/2026) — hecha

**Qué se hizo**
- **Migración** `20261222140000_add_support_to_portal_chats`:
  - `portal_chats`: `support_account_id` (FK accounts, nullify), `support_session_id` (FK support_sessions, nullify) y
    `support_problem` (el problema mientras elige la empresa);
  - `portal_chat_messages`: `choices` (botones) y `support` (respuesta de soporte).
  - Corrida en test y dev; `schema.rb` a mano.
- **`PortalCommunity::SupportAnswer`:**
  - Entra solo en el portal de Dali, con sesión del panel, cuando escribe un problema (`Support::ProblemText`, que
    salió de `Assistant::SupportTools`), cuando la plática espera la empresa o cuando hay una revisión abierta. Lo
    demás sigue con los artículos (`ChatAnswer`), igual que antes.
  - **D2:** si está en varias empresas activas, pregunta «¿De cuál de tus empresas hablamos?» con un botón por empresa
    (hasta 8). Acepta el botón o el nombre escrito. El problema espera en la plática y se revisa al elegir.
  - Con la empresa: sus permisos ahí (`Access::Grant.for(account_user)`) y las mismas funciones que Dali en el panel
    (solo las de soporte; otra función se niega). La revisión es `SupportSession` con `source: 'portal'` y queda en la
    plática: la siguiente pregunta sigue la misma (`session_id`).
  - **D8:** gpt-4o, con la llave de Kontrolya (como el resto del chat de Dali).
  - Reglas: las de soporte del panel + «aquí no hay pantallas que abrir», «otra empresa → Nueva conversación», «cómo
    se usa → guías».
- **Controlador del chat:** `support_reply`; las respuestas traen `support` y `choices`. Un 👎 en una de soporte se
  guarda, pero no busca otra respuesta en los artículos ni levanta el caso (`retryable?` las excluye; el caso es F10).
- **Pantalla del portal** (`PortalChat.vue`): botones debajo de la última respuesta (se mandan como si los escribiera)
  y la zona horaria del navegador (`tz`) en cada pregunta. Compila («Compiled successfully»).

**Pruebas**
- `support_answer_spec.rb` (5): cuándo entra; una empresa revisa directo y guarda la revisión del portal; varias →
  botones y al elegir revisa; misma revisión en la siguiente pregunta y función ajena negada; sin respuesta de la IA.
- `chats_controller_spec.rb` (+2): de punta a punta con botones, elegir y 👎 sin reintento; una pregunta de uso
  sigue a los artículos.
- Todo lo de soporte, Dali y el chat del portal: 351, 0 fallas.

**Ya fallaban antes (no es de F9):** 5 de `public/.../articles_controller_spec.rb` y `categories_controller_spec.rb`
(responden 500 también sin estos cambios).

**Sin probar en navegador ni con la IA real** (F11, con OK).

### F10 · Escalar a caso con el diagnóstico (22/12/2026) — hecha

**Qué se hizo**
- `Support::Escalation`:
  - El caso va a Tickets de la cuenta de Kontrolya (la dueña del portal de Dali), con la configuración de casos de
    ese portal (`community['case']`: tipo, prioridad, agente, equipo). El solicitante es el configurado o, si no hay,
    el primer Administrador. Solo pide que esa cuenta tenga Tickets (`available?`); no depende de que el chat tenga
    prendidos sus casos por 👎.
  - Es interno: título «Soporte · <empresa> · «<problema>»». La descripción lleva el problema, la empresa y el usuario
    (correo y rol), qué se revisó, lo que salió mal (título, detalle y código) y lo que agregó el usuario. La revisión
    queda `escalated` con su caso; uno por revisión.
  - **Automático (capa ④, D6):** solo con fallas nuestras (`system.*` en falla). Si otra empresa reportó la misma
    falla en las últimas 6 h, no abre otro caso: agrega una nota «También le pasa a <empresa>» al que ya existe.
- **Dali (panel y portal)**, en `Assistant::SupportCaseTools`:
  - `support_offer_case` → botones «Sí, levanta el caso a soporte» / «No, así está bien»;
  - `support_escalate` → solo después de que dijo que sí; responde «te escriben a tu correo»;
  - `support_check` trae `auto_case` cuando lo levantó solo, y Dali lo dice («es falla nuestra, no tienes que hacer nada»).
- **Hueco cerrado:** entre turnos el historial de Dali es solo texto, así que la IA no recuerda el `session_id`. Ahora
  `support_offer_case`, `support_escalate` y `support_close` usan la revisión abierta más reciente de esa persona
  (2 h) si no lo trae; en el portal se inyecta la de la plática.
- Reglas: cuándo ofrecer el caso, levantarlo solo con un sí, no insistir si dice que no, decir el automático tal cual.

**Pruebas**
- `escalation_spec.rb` (3): caso confirmado con todo el diagnóstico y uno solo por revisión; automático solo con falla
  nuestra y nota en el de otra empresa; sin Tickets no hay a dónde.
- `support_tools_spec.rb` (+2): ofrecer → botones → levantar sin `session_id`; automático desde `support_check`.
- Todo lo relacionado: 356, 0 fallas.

**En dev:** el portal de Dali es el #422 de la cuenta 2; sus casos del chat están apagados y sin solicitante, así que
los casos de soporte usarían al primer Administrador de la cuenta 2. Conviene configurar el solicitante, el tipo de caso
y el equipo en el Centro de ayuda › Comunidad › Casos.

### F11 · Prueba real en dev (22/12/2026) — hecha

**Cómo se probó:** script con preguntas del soporte diario contra chatwoot_dev, con la IA real. En el panel, Dali de
la cuenta 2 con gpt-4o-mini (el modelo de la cuenta); en el Centro de ayuda, el portal de Dali (#422) con gpt-4o. Se
anotó cada revisión que pidió Dali, lo que contestó y los tokens. Cinco corridas (la 1.ª del panel falló por el script).

**Lo que salió y se corrigió**
| # | Qué pasó | Arreglo |
|---|---|---|
| 1 | «No me llegan los correos» levantaba un **caso automático** por `system.mail.not_configured` (correos del sistema), que no tiene que ver; Dali solo decía «es falla nuestra» y tapaba lo real («Develop» sin correos desde el 19/11) | Automático solo con lo nuestro que bloquea (`AUTO_CODES`: colas, errores 500, IA de plataforma, cola de reparto); con `auto_case` Dali explica primero lo suyo |
| 2 | Los correos del sistema salían en **todas** las respuestas | `System#call(mail:)`: solo si el problema va de avisos, invitaciones o contraseña |
| 3 | Dali **inventaba el `session_id`** en el turno siguiente (era obligatorio en las definiciones) y caía en una revisión ya escalada: «ya está con soporte» sin caso | `session_id` opcional («si no lo sabes, omítelo»); uno que no es de una revisión abierta se ignora y se usa la abierta más reciente; «ya está con soporte» solo si no queda ninguna abierta |
| 4 | Ofrecer el caso después de uno automático fallaba | Responde «esto ya está con soporte» (`already_raised`) sin abrir otro |
| 5 | La campaña nombrada no se revisaba a fondo (la IA no mandó `campaign`) | Se busca la campaña cuyo nombre aparece en lo que escribió (`Assistant::SupportHints`) |
| 6 | Botones «Revisa a fondo» de Correo y Telegram para un problema de WhatsApp | Primero (o solo) las bandejas del canal que nombró |
| 7 | gpt-4o-mini contaba todas las bandejas aunque preguntara por correos | A la IA solo le llegan las del canal que nombró (la revisión guardada conserva todo) |
| 8 | Caso con título en inglés («Support · …») cuando quien pregunta usa inglés | El caso se escribe en el idioma del portal de Dali (español si no tiene) |
| 9 | Quedaban los botones «Sí / No» después de levantar el caso | `support_final_suggestions` los quita |
| 10 | «No es algo que tú hayas hecho» dicho de una bandeja sin mensajes | Regla: solo de los hallazgos que lo dicen; y si nombró un canal, solo ese |

**Lo que salió bien sin cambios:** permisos («eres Administrador, tienes acceso a exportar»), errores de pantalla
(ninguno en 7 días → pide el dato), agente IA en la #648 («el seguimiento ya terminó»), «¿cómo creo una campaña?» sigue
yendo a las guías, y en el portal: revisar → ofrecer con botones → «sí» → caso.

**Nota del script:** la conversación se busca por el número que ve el usuario (#648), no por el id interno (18631).

**Gasto:** ~0.82 M tokens de gpt-4o-mini y ~46 k de gpt-4o en las cinco corridas (aprox. 0.25–0.30 USD). Cada llamada
de Dali en el panel manda ~84 k caracteres (96 funciones + reglas); soporte es ~8 % de eso. Reducirlo es aparte.

**Quedó en dev (registros de prueba, cuenta 2):** revisiones de soporte #1–#20, casos #703–#708 en Tickets, pláticas
del portal #4–#7 e hilos de Dali del usuario 1.

**Sin probar en real:** elegir empresa con botones (D2: en dev nadie está en dos empresas), «probar sin guardar»,
soluciones pasadas (aún no hay aprobadas) y un caso automático por falla nuestra real.

**Pruebas:** +9 (deducción por texto, `session_id` inventado, caso en español, botones, correo del sistema). Todo lo
relacionado: 361, 0 fallas. Una prueba fallaba a veces: el correo de fábrica con un nombre con acento en español;
se fijaron los correos.

### F12 · Pantalla «Soluciones» para Kontrolya (22/12/2026) — hecha

**Dónde:** Centro de ayuda › portal «Guías de Dali» › Comunidad › pestaña **«Soluciones»**. Solo aparece en el portal
de Dali y para administradores; la API lo vuelve a revisar (`SupportSolution.reviewer?`: administrador de la cuenta dueña
del portal).

**Qué se hizo**
- `Api::V1::Accounts::PortalSupportSolutionsController` (`…/portals/:slug/support_solutions`):
  - `index?view=pending|review|approved|discarded`: conteo por estado y, por cada solución, su origen (del sistema o
    escrita), tema, hallazgos, cuántas veces funcionó y falló, en cuántas empresas, cuándo se sugirió por última vez,
    quién la revisó, y el problema que contó el usuario con su caso, si lo hubo. Aprobadas: las que más funcionan primero.
  - `update decision=approve|discard|save`: aprobar (con título y pasos corregidos), descartar, o corregir el texto
    de una ya aprobada sin cambiarle el estado.
- `PortalSupportSolutions.vue`: cuatro vistas (Por revisar · Fallaron · Aprobadas · Descartadas), aprobar, corregir
  texto, descartar y volver a aprobar; aviso en «Fallaron» (se retiró sola por fallar más de lo que funcionó).
  Componentes nativos (`woot-button`, `woot-input`, `TableFooter`, `EmptyState`), como el reporte del chat.
- **Casos pasados (§7):** al resolverse o cerrarse un caso ligado a revisiones de soporte, `Support::LearnFromCaseJob`
  toma el motivo del cierre o, si no hay, la última nota interna de una persona (las automáticas como «También le
  pasa a …» no cuentan) y la deja como solución **por revisar**. Una sola vez: la nota queda en la `resolution` de la
  revisión, ligada a la solución. Callback en `CaseTicket` (solo encola si el caso tiene revisiones de soporte).

**Pruebas:** `portal_support_solutions_controller_spec.rb` (3: listar con problema y conteos; aprobar corrigiendo,
corregir aprobada, descartar; solo administrador y solo portal de Dali) y `learn_from_case_job_spec.rb` (2: nota de
soporte → por revisar una sola vez, sin contar la automática; sin nota no aprende y otro caso ni se encola). Todo lo
relacionado, más los modelos de `CaseTicket`: 397, 0 fallas. Compila («Compiled successfully»).

**Sin probar en navegador** (como las demás fases).

### F13 · Automatizaciones (22/12/2026) — hecha

**D13 aplicada como se recomendó** (el usuario dijo «continuar»): bitácora en Redis, las últimas 20 por regla, 7 días.

**Qué se hizo**
- **Bitácora** `Support::AutomationLog` (`support:automation:<regla>`): fecha, evento, conversación, resultado
  (`matched` · `no_match` · `invalid` · `error`) y las acciones que tronaron con su error. Nunca truena. Guarda desde
  cuándo registra (`support:automation:since`): mientras sea más nueva de 7 días, Dali dice «desde el 22/12 (antes no se
  registraba)» en lugar de «en los últimos 7 días».
- **Dónde se anota:** `AutomationRuleListener#run_rule` junta los cuatro bloques repetidos (evaluar → actuar) y anota.
  `ConditionsFilterService` dice el resultado (`outcome`, `error`); `ActionService` junta las acciones que fallan
  (`failures`); antes solo iban al rastreador. El listener usa `try` para esos datos (las pruebas de upstream usan dobles).
- **Revisión** `automation` (`Support::Checks::Automations`, solo Administrador):
  - vistazo: cada regla con su evento; apagada, con acciones que fallaron (cuál y el error), o cuántas veces se cumplió;
  - a fondo (por nombre o número): prendida, condiciones válidas, «Si Bandeja igual a Ventas → Agregar una etiqueta»
    (mismas palabras de la pantalla de Automatizaciones), sus últimas ejecuciones y cada acción que falló;
  - con conversación: si se evaluó ahí; si no se cumplió, **cuál condición no se cumple hoy** (cada una sola, con
    `Support::AutomationWords::OneCondition`, sin volver a validar para no marcar la regla). Las de «cambió» no se
    pueden repetir y se dice.
- **Dali:** `automation` en `support_check` (+ `automation`: nombre o id); si no lo manda, la regla cuyo nombre aparece
  en lo que escribió. Regla: «la automatización no hizo nada / no asignó / no etiquetó» → automation.
- Nombres en `config/support/automations.yml`.

**Pruebas:** `checks/automations_spec.rb` (5: bitácora y condición que no se cumple; acción que truena en la regla y en
el vistazo; apagada / sin correr / no evaluada; texto de la ventana; solo Administrador) y `support_tools_spec.rb` (+1:
la que nombró). Todo lo relacionado, más las pruebas de automatizaciones existentes: 491, 0 fallas. En dev (solo
lectura): el vistazo y una regla a fondo de la cuenta 2 leen bien las reglas reales.

**Nota:** al escribirla hubo ~2 min con un error de sintaxis en `automation_log.rb`; el log de dev no muestra que se haya
cargado (ninguna automatización corrió en ese rato).

### F14 · Conocimiento del agente y archivos (22/12/2026) — hecha

**D15 aplicada como se recomendó** (el usuario dijo «continúa»): del ERP solo el último error guardado; Dali nunca se
conecta a la base del cliente para revisar.

**Qué se hizo**
- `Support::ResourceStatus` (Redis, 30 días): el último resultado de lo que se consulta afuera y antes no dejaba rastro.
  - **ERP:** `ExternalDb::QueryRunner#perform` lo anota (ok / error con el nombre de la consulta). Un parámetro mal dado
    (`ParamError`) no cuenta: es del cliente, no de la conexión.
  - **Hoja en vivo:** `SheetQueryService#refresh_if_live` lo anota (antes solo iba al log y seguía con la foto).
- **Revisión `knowledge`** (`Support::Checks::Knowledge`, permiso de Agentes IA):
  - respuestas predefinidas sin OpenAI, sin vectorizar o con falla y su motivo (`CannedResponseFinder#summary`, lo mismo
    que la pantalla);
  - fuentes (Docs, Hojas, foro): error al sincronizar con su motivo (ya lo guardaban los jobs), nunca sincronizadas,
    vacías, atoradas sincronizando (>30 min), hoja en vivo que no se lee («usa la última foto del …»);
  - conexiones al ERP: el error en palabras (usuario o contraseña · no llega al servidor · no encuentra la base · error
    de la consulta) con el texto original; a fondo, «respondió el …» o «no hay consultas registradas».
- **Revisión `files`** (`Support::Checks::Files`): el espacio (lleno → no se sube nada a mano; lo de los clientes sí
  llega), el tope y los tipos del lugar (conversaciones / expediente / evidencias) y, con nombre y tamaño, si ESE archivo
  entra (`UploadRules.error_for`, con el tope de la cuenta y del canal), en español.
- **Dali:** `knowledge` y `files` en `support_check` (+ `source`, `file_name`, `size_mb`, `place`, `channel`) y sus reglas.
  Las revisiones de la v1.3 viven en `Assistant::SupportMoreChecks`.

**Pruebas:** `checks/knowledge_spec.rb` (3: predefinidas con motivo, Doc con error, nunca sincronizado, hoja en vivo;
ERP sin registro → error en palabras al fallar una consulta real del runner → «respondió» → el parámetro mal dado no
cuenta; sin acceso) y `checks/files_spec.rb` (2). Todo lo relacionado (más ERP, hojas y automatizaciones): 459, 0 fallas.
En dev (solo lectura): la cuenta 2 sale «al día» y «catalogo.zip no entra: No se permiten archivos .zip…».

**Sin tocar el baseline de estilo:** `sheet_query_service.rb` sigue con sus 18 observaciones de antes; `query_runner.rb` en 0.

### F15 · Agenda y Google Calendar (22/12/2026) — hecha

**Qué se hizo** — revisión `calendar` (`Support::Checks::Calendar`), solo con lo que el sistema ya guarda; no llama a
Google:
- **Tu calendario:** la cuenta sin Google Calendar activado; tu conexión (o «no lo has conectado»: lo agendado queda solo
  en el sistema y sin invitación); el aviso de cambios de Google vencido (lo que cambias en Google tarda en llegar).
- **Tus tareas agendadas** (30 días, las que organizas): las que no llegaron a Google, agrupadas por motivo en palabras
  (Google ya no acepta tu conexión → «Reconectar» · sin permiso en ese calendario · el calendario ya no existe), con
  ejemplos y el error original; las atoradas sin mandarse (>15 min); las que quedaron solo en el sistema por no tener
  Google conectado.
- **Una tarea a fondo** (título o id; las tuyas, o cualquiera si eres Administrador): en Google con sus invitados, no
  llegó y por qué, vive solo aquí, pendiente, cancelada; y si su organizador no tiene Google conectado.
- **El calendario de un compañero:** tú sin Google conectado (se ve con TU conexión) · él sin conectar · y, si los dos
  están, que lo que ves lo decide lo que te compartió en Google (estado «unknown»: no se adivina), con cómo pedírselo
  («Compartir mi calendario»; para agendarle, «Hacer cambios»).
- **Dali:** `calendar` en `support_check` (+ `meeting`, `coworker`) y su regla.

**Pruebas:** `checks/calendar_spec.rb` (4). Todo lo relacionado: 402, 0 fallas. En dev (solo lectura): los tres usuarios
conectados de la cuenta 2 salen conectados y sin tareas fallidas.

### F16 · Importaciones (22/12/2026) — hecha

**D14 aplicada como se recomendó** (el usuario dijo «continúa»): solo las filas rechazadas y su motivo, máx. 500 leídas.
Al revisar resultó que dos de las tres ya las guardaban; no hizo falta tabla nueva:
- **contactos:** el CSV de rechazados (`data_imports.failed_records`, con la columna «errors») ya existía; se leen hasta 500.
  Nuevo: un archivo que no se pudo leer guarda su motivo en `processing_errors` (antes solo quedaba «failed»).
- **cobranza:** `receivable_imports.stats.errors` ya guardaba `{ row, reason }` (hasta 200). Nuevo: el archivo de cartera
  que no se pudo leer (no deja `ReceivableImport`) queda en `Support::ResourceStatus('receivable_import', cuenta)`.
- **demo:** es todo o nada (transacción); nuevo: por qué no entró la última, en `ResourceStatus('demo_import', cuenta)`.

**Qué se hizo** — revisión `import` (`Support::Checks::Imports`, solo Administradores: ellos importan):
- por importación de los últimos 30 días: «de N filas entraron M; X no», agrupado por motivo, los más frecuentes primero,
  con filas de ejemplo (nombre / correo / teléfono, o «fila N»); sin contar los folios repetidos de la cartera (no son
  rechazo: se tomó el otro);
- el archivo que no se pudo leer (contactos, cartera) y la demo que no entró, con el motivo, mientras no haya una más
  nueva que sí entró; la importación de contactos atorada (>30 min).
- **Dali:** `import` en `support_check` (+ `import_kind`: contacts / receivables / demo) y su regla.

**Pruebas:** `checks/imports_spec.rb` (6, incluido el CSV malformado real por `DataImportJob`) y +1 en
`demo_kits_spec.rb`. Todo lo relacionado (con importación de contactos, cobranza y demos): 401, 0 fallas.
En dev no hay ninguna importación (0 y 0): queda solo con las pruebas.

### F17 · Acceso y avisos (22/12/2026) — hecha

**Qué se hizo** — revisión `access` (`Support::Checks::Access`), con lo que ya guarda el sistema:
- **Siempre:** la cuenta suspendida (nadie entra) y los correos del sistema caídos (invitaciones, avisos y «olvidé mi
  contraseña» no llegan; misma condición que F7, ahora `Support::Checks::System.mail_down?`).
- **Tus avisos:** cuáles de los principales tienes apagados por correo, con las palabras de «Preferencias de
  notificación»; push apagado; o push activado sin ningún navegador ni celular que lo permita.
- **Un compañero** (`person`, nombre o correo; solo Administradores): no está en la cuenta (la invitación no se creó o
  fue a otro correo) · no ha aceptado su invitación (cuándo se le mandó) · la aceptó pero nunca ha entrado · puede entrar,
  con su rol y su última entrada.
- **Dali:** `access` en `support_check` (+ `person`) y su regla.

**Pruebas:** `checks/access_spec.rb` (3). Todo lo relacionado: 361, 0 fallas. En dev (solo lectura): sale el aviso de
correos caídos (real en dev: sin sendmail, ver diag/revision_correos), avisos apagados del usuario 1 y un compañero con
la invitación pendiente desde el 20/03.

**Pendiente para D16:** un botón «Reenviar invitación» (hoy no existe para el Administrador; Dali solo dice cómo).

### F18 · Reglas de cada módulo — parte 1: Tickets (22/12/2026) — hecha

Va por partes (un commit cada una): Tickets → Centro de ayuda → Oportunidades → llamadas → encuestas.

**Qué se hizo** — revisión `module_rules` (`rules_module: tickets`, `ticket`: número o folio;
`Support::Checks::Rules::Tickets`, con acceso a Tickets). Lee las Reglas de automatización y las Políticas SLA contra
ESE caso, sin cambiar nada:
- **Asignación** (si no tiene a nadie): el responsable fijo de su contacto (las reglas no lo reasignan) · ninguna regla
  asigna · por regla que asigna: a una persona o equipo que ya no existe (falla silenciosa del motor) · la primera
  condición que no se cumple, en palabras («Pide que el tipo sea «Ventas» y este caso tiene «Soporte»») · o que hoy sí
  aplica (estado «unknown»: cambió algo después, se asignó a mano, otra regla se detuvo antes); el texto del mensaje no
  se reevalúa.
- **Vencimiento:** la clase sin SLA (Oportunidad, Orden de trabajo, Proyecto: el monitor no la vigila) · sin vencimiento
  (sin fecha ni tiempo de resolución) · cuándo vence y su SLA · y si alguna regla con «SLA vencido» avisa a alguien
  (si no, «Nadie recibe aviso cuando un caso vence»).

**Pruebas:** `checks/rules/tickets_spec.rb` (5). Todo lo relacionado: 358, 0 fallas. En dev (solo lectura), un hallazgo
real: en la cuenta 2 las reglas «Soporte → Equipo Soporte» y «SLA vencido → Escalar» asignan a los equipos «Soporte
Técnico» y «Soporte Senior», que no existen (solo hay «infra qa»): nunca han podido asignar. Y ninguna regla avisa al
vencer.

### F18 · parte 2: Centro de ayuda (22/12/2026) — hecha

**Qué se hizo** — `module_rules` con `rules_module: portal` y `article` (título o id;
`Support::Checks::Rules::Portal`). Lo que decide la portada pública, contra ESE artículo:
- el Centro de ayuda archivado (no se ve nada) · el artículo en borrador o archivado («Publicar»);
- sin categoría (sale solo en «Sin categoría»; ese bloque sale en todos los idiomas);
- su categoría en otro idioma: solo sale en …/hc/<portal>/<idioma>, la portada abre en el principal;
- fuera de los primeros 5 de su categoría (estado «unknown»: sí está, al abrir la categoría y en la búsqueda);
- si todo está bien: «Se ve en el Centro de ayuda …» con su liga.

Hallado al leer el código (no se tocó, es del sistema): un borrador abre con su liga directa
(`Public::…::ArticlesController#set_article` no filtra por publicado).

**Pruebas:** `checks/rules/portal_spec.rb` (3). Todo lo relacionado: 353, 0 fallas. En dev (solo lectura): en «Guías de
Dali» hay 32 borradores y 87 publicados; uno en borrador y uno visible salen bien, con su liga.

### F18 · parte 3: Oportunidades (22/12/2026) — hecha

**Qué se hizo** — `module_rules` con `rules_module: funnel` y `conversation` (`Support::Checks::Rules::Funnel`, con acceso
a Ventas). Lo que hace `Kanban::FunnelMover`, contra ESA conversación, sin mover nada:
- **No entró:** ningún embudo con «Movimiento automático» toma su bandeja · su contacto ya había escrito (entra sola solo
  la primera conversación de un contacto nuevo) · contacto de uso interno.
- **En un embudo sin «Movimiento automático»:** solo se mueve a mano.
- **Convertida** (ya no se mueve) · **descartada** (sale solo con un caso nuevo o si el cliente vuelve a escribir).
- **Hacia adelante:** a qué columna pasa y cuándo, en palabras («Pasa a «Cita» cuando se agenda una cita»); si ya pasó
  lo que la movería y no se movió (ya tiene la etiqueta, ya se le contestó, ya se resolvió: estado «unknown», con por qué
  suele pasar); ninguna columna adelante con disparador; y que nunca la regresa a las de atrás.

**Pruebas:** `checks/rules/funnel_spec.rb` (3). Todo lo relacionado (con el embudo): 382, 0 fallas. En dev ningún embudo
tiene «Movimiento automático»: la revisión lo dice («Ningún embudo… toma la bandeja «Develop»»).

### F18 · parte 4: llamadas de WhatsApp (22/12/2026) — hecha

**Qué se hizo** — `module_rules` con `rules_module: calls` (`inbox` opcional; `Support::Checks::Rules::Calls`). Por bandeja
de WhatsApp, lo que decide `Whatsapp::IncomingCallService` y a quién le suena (`Calls::Broadcaster`):
- la cuenta sin llamadas · la bandeja que no es API oficial · llamadas apagadas en la bandeja · solo salientes;
- configurada a mano: Meta solo avisa si en la App de Meta está marcado «calls» (falla si nunca ha llegado una);
- a quién suena, con las palabras de la pantalla, y si a ti no porque no estás en esa bandeja; solo suena con el
  sistema abierto;
- cuántas entrantes en 7 días y cuántas nadie contestó, fallaron o se rechazaron.

**Pruebas:** `checks/rules/calls_spec.rb` (3). Todo lo relacionado (con llamadas): 387, 0 fallas. En dev (solo lectura):
la única bandeja de WhatsApp de la cuenta 2 tiene las llamadas apagadas.

### F18 · parte 5: encuestas (22/12/2026) — hecha · **F18 completa**

**Qué se hizo** — `module_rules` con `rules_module: surveys` y `conversation` o `ticket`
(`Support::Checks::Rules::Surveys`). Las tres encuestas, que no se enciman:
- **de la conversación (CSAT):** se mandó (y si ya la contestó) o no salió · todavía no está resuelta · la bandeja sin
  «Activar encuesta de satisfacción (CSAT)» · es de una campaña · se mandó la del caso en su lugar;
- **del caso al cerrarlo:** ya calificó · ya se le pidió (cuándo) · la cuenta no la pide · clase sin calificación
  (solo Soporte y Orden de trabajo) · todavía abierto · el tipo con «Pedir calificación al cliente al cerrar» apagado ·
  de uso interno · la manda una del módulo Encuestas · sin cliente · la nota de «no se pudo mandar»;
- **del módulo Encuestas:** sus invitaciones de esa conversación o caso y en qué quedaron (espera su hora, se mandó,
  no se pudo mandar sola —con su liga—, contestada, no tocaba, venció).
- **Dali:** `module_rules` ahora pasa todos los registros de cada módulo (encuestas usa conversación o caso);
  +1 en `support_tools_spec` (va a la revisión del módulo y, si el módulo no existe, dice cuáles hay).

**Pruebas:** `checks/rules/surveys_spec.rb` (2) y +1 en `support_tools_spec`. La pila completa de F13–F18 (soporte,
automatizaciones, ERP, embudo, llamadas, encuestas, plantillas de mensaje, importaciones): 559, 3 fallas, las 3 en
`case_survey_spec.rb` y **ajenas**: fallan igual sin estos cambios (un webhook de la base de pruebas intenta salir a
una dirección externa y WebMock lo bloquea). En dev (solo lectura) no hay conversaciones resueltas ni casos cerrados en
la cuenta 2: con una abierta y un caso abierto dice «sale al resolverla» / «se pide al resolverlo o cerrarlo».

**Con esto la v1.3 queda completa (F13–F18).** Queda D16 («¿Dali arregla?», con botón y confirmación): candidatos ya
vistos en el camino: «Reenviar invitación» (F17) y corregir reglas que apuntan a equipos o personas que ya no existen
(F18).

### F19 · Mecanismo «Arreglar» (22/12/2026) — hecha

**D16a–D16f confirmadas como se recomendaron** (el usuario dijo «continúa»): lote 1 primero, solo en el panel, deshacer
24 h, el mismo permiso que la pantalla, bitácora en tabla y lo que funcionó cuenta como solución.

**Se reusa lo que ya había:** las propuestas de Dali que esperan «Confirmar» (tarjeta `ProposalCard.vue`, ruta
`POST …/assistant/proposals/:id/confirm`, `Assistant::Executor`). Un arreglo es una propuesta más, de tipo
`support_fix`; no hizo falta pantalla ni ruta nuevas.

**Qué se hizo**
- `Support::Finding#fix` (`{ key, params }`): lo pone la revisión; no va en `to_h`, el modelo no lo ve.
- `Support::Fixes` (registro) y `Support::Fixes::Base`: `allowed?` (mismo permiso que la pantalla) · `needed?` (¿sigue
  el problema?) · `preview` (lo que dice la tarjeta) · `apply!` (→ antes / después) · `reversible?`.
- `Support::FixTicket`: ficha de un solo uso en Redis (10 min, ligada a persona, cuenta y sesión). Se cobra con GET +
  DEL en una transacción (`Redis::Namespace` no le pone el prefijo a GETDEL).
- `Assistant::SupportFixOffers`: `support_check` devuelve las tarjetas (`proposals`, hasta 3) solo en el panel
  (`support_source != 'portal'`), solo si la persona puede y si el problema sigue; al modelo solo le llega
  `fixes_offered` (los títulos), con una regla: «quedó un botón abajo; NUNCA digas que ya lo arreglaste».
- `Assistant::SupportFixRunner#run_support_fix`: solo cuenta la ficha (lo demás que mande el navegador se ignora);
  vuelve a validar el permiso y que el problema siga («Ya estaba arreglado: no cambié nada»), aplica en una transacción,
  deja `SupportFixLog` y vuelve a revisar («Listo: ya quedó arreglado» o «sigue viendo el problema: levanta un caso»).
- Tabla `support_fix_logs` (persona, cuenta, sesión, arreglo, hallazgo, params, antes, después, desde dónde, deshecho).
- Piloto **A6** `own_email_notices`: enciende tus avisos por correo principales apagados (revisión de acceso, F17).
- Panel: la tarjeta `support_fix` (título «Arreglo», renglones Qué / Cambia / Deshacer) no manda nada del formulario.

**Pruebas:** `spec/services/support/fixes/own_email_notices_spec.rb` (4: la tarjeta y lo que ve el modelo; confirmar
aplica, deja bitácora con el antes y la ficha no sirve dos veces aunque el navegador mande otra clave; ya arreglado no
toca nada; la ficha de otra persona no sirve; en el portal no salen) y `requests/…/assistant_support_fix_spec.rb` (2,
por la ruta real de «Confirmar»: se arregla; una ficha inventada → 422 sin tocar nada). Asistente + soporte: 423, 1
falla ajena ya conocida (`assistant_portal_spec.rb:19`). Compila. En dev (solo lectura, sin aplicar): al usuario 1 de
la cuenta 2 le saldría «Encender tus avisos por correo: …» · «Apagados → Encendidos».

**Prueba en dev (con OK del usuario, 22/12):** se aplicó A6 al usuario 1 de la cuenta 2 por el mismo camino del botón:
«Listo: ya quedó arreglado», bitácora #1 con el antes (`email_conversation_assignment`) y la revisión ya no lo ve.

### F20 · Lote 1 de «Arreglar» (22/12/2026) — hecha

Cada arreglo sale del hallazgo que ya existía; la tarjeta solo aparece si la persona puede, no hay impedimento y el
problema sigue. Al molde (`Support::Fixes::Base`) se le sumó `blocker` (por qué ahora no se puede aunque tenga permiso;
el botón no sale y, si apareció después, al confirmar se dice) y `done` (lo que dice la tarjeta al terminar).

```
  arreglo                 sale de                                   quién                 qué hace
  ──────────────────────────────────────────────────────────────────────────────────────────────────────────────
  A1 resend_invitation    access.person.invitation_pending (F17)    Administrador         lo mismo que «Reenviar»
     impedimento: correos del sistema caídos · no se ofrece si se le mandó hace < 10 min (no se le manda una tras otra)
  A2 retry_messages       message.<proveedor>.<código> (F4)         en la bandeja + ve    vuelve a mandar el mismo texto
     solo fallas pasajeras: `retry: true` en el catálogo (WhatsApp 131056, 130429) o sin código; hasta 5 mensajes
  A3 knowledge_resync     knowledge.source.sync_error/stuck/never   editar Agentes IA     «Sincronizar ahora» (Doc/Hoja)
     impedimento: sin OpenAI en la cuenta
  A3 canned_retry         knowledge.canned.failed (F14)             editar Agentes IA     «Reintentar» (hasta 200)
  A4 reset_assignment_q.  system.assignment.queue_out_of_sync (F7)  Administrador         reacomoda los turnos
  A5 enable_csat          rules.surveys.csat_off (F18)              Administrador         enciende la encuesta (deshacer)
  A6 own_email_notices    access.notifications.email_off (F17)      tú                    (F19)
```

**Pruebas:** `spec/services/support/fixes/lote1_spec.rb` (9): A1 solo Administrador, manda la invitación y no se
ofrece otra vez enseguida; con correos caídos no sale · A2 se ofrece con 131056 y no con 131047; manda el mismo texto,
quita el error, y quien no está en la bandeja no puede · A3 resincroniza el Doc con error (y sin OpenAI no) y reintenta
las predefinidas · A4 reacomoda (agente no puede) · A5 enciende y guarda el antes · el botón dice su propio «hecho» y
un impedimento nuevo lo frena al confirmar. Asistente + soporte: 413, 1 falla ajena ya conocida
(`assistant_portal_spec.rb:19`).

**En dev (solo lectura):** la cuenta 2 hoy no tiene mensajes con falla pasajera, conocimiento con error ni reparto
desacomodado; la invitación pendiente de «Agente Ventas» NO ofrece botón porque los correos del sistema están caídos
(impedimento correcto). 7 bandejas con CSAT apagada: A5 sale al revisar por qué no llegó la encuesta de una conversación
resuelta de esas bandejas.

### F21 · Deshacer, bitácora en «Soluciones» y memoria (22/12/2026) — hecha

**Deshacer (D16c).** Los reversibles (A5 encuesta CSAT, A6 tus avisos) devuelven `undo_until` (24 h) al confirmarse y
la tarjeta muestra «Deshacer · puedes deshacerlo hasta …». `POST …/assistant/proposals/:id/undo` (solo propuestas
`support_fix` ya hechas) → `Assistant::SupportFixRunner#run_support_fix_undo`: solo quien lo hizo, una vez, dentro de
24 h, si el arreglo es reversible y si sigue teniendo el permiso; se deshace en una transacción con lo que guardó la
bitácora y queda `undone_at`. A6 solo apaga los avisos que encendió el arreglo (lo que la persona cambió después a mano
se respeta); A5 regresa la encuesta a como estaba.

**Bitácora en «Soluciones» (D16e).** Nueva vista «Arreglos de Dali» (`?view=fixes`) en la misma pantalla y con el mismo
permiso (revisores de Dali): cuándo, qué arreglo, quién lo pidió, empresa, antes → después, hallazgo y si se deshizo.

**Memoria (D16f).** Si el arreglo funcionó (la revisión ya no lo ve), el «qué hacer» de ese hallazgo queda como solución
aprobada (`Support::Solutions.learn_from_finding!`), sin cerrar la sesión (puede haber otros botones pendientes).

**Pruebas:** `assistant_support_fix_spec.rb` +2 (deshacer una vez y no dos; se aprende la solución; pasadas 24 h no se
deshace y no toca nada), `portal_support_solutions_controller_spec.rb` +1 (vista «Arreglos»; un agente no la ve),
`lote1_spec.rb` (A5 se deshace). Asistente + soporte + Soluciones: 419, 1 falla ajena ya conocida
(`assistant_portal_spec.rb:19`). Compila.

### F22 · Lote 2 de «Arreglar»: hay que elegir (22/12/2026) — hecha

**Cómo se elige sin abrir un hueco.** El molde suma `options` ([[valor, texto], …] armadas por el servidor) y
`question`. La tarjeta muestra la pregunta con un selector nativo y «Confirmar» se habilita al elegir; del navegador
solo llega `choice`, y el servidor la acepta solo si está entre las opciones que él vuelve a armar al confirmar
(`Support::Fixes::Base#choose!`; si no: «Elige una opción.» y no se toca nada). Si hay que elegir y no hay opciones
(p. ej. ningún embudo con Movimiento automático), la tarjeta no sale.

```
  arreglo               sale de                                 quién                         elige
  ───────────────────────────────────────────────────────────────────────────────────────────────────────────
  B1 rule_target        rules.tickets.rule_target_missing       Administrador                 equipo / persona
     guarda el nombre, como la pantalla de reglas; deshacer solo si la regla sigue como la dejó el arreglo
  B2 funnel_entry_inbox rules.funnel.no_board                   Administrador (*)             embudo
     agrega la bandeja a la entrada; entran solas las conversaciones nuevas (la de ahora no se mueve)
  B3 publish_article    rules.portal.draft                      Administrador o miembro del   — (solo confirma)
                                                                Centro de ayuda
```

(*) El plan decía «Ventas», pero la pantalla de embudos solo deja editar al Administrador
(`KanbanTypeProcessPolicy#update?`); por D16d manda el permiso de la pantalla. Corregido en el catálogo.

**Pruebas:** `spec/services/support/fixes/lote2_spec.rb` (6): B1 la revisión lo ofrece con la pregunta y los equipos
de la cuenta, un agente no; sin opción o con una inventada no cambia nada; con la elegida guarda el nombre y se deshace;
si la regla cambió después, no se deshace · B2 ofrece los embudos, agrega la bandeja y se deshace; un agente no; sin
embudos no sale · B3 publica sin preguntar, un agente no, y se deshace. Asistente + soporte + Soluciones: 425, 1 falla
ajena ya conocida (`assistant_portal_spec.rb:19`). Compila.

**En dev (solo lectura):** a la cuenta 2 le saldría «Cambiar a quién asigna la regla «Soporte → Equipo Soporte»» ·
«Equipo «Soporte Técnico» (ya no existe) → el que elijas» con la opción «infra qa», y «Publicar «¿Me tramitan mi
cédula profesional?» en «Universidad Casauranc»».

### D17 · El botón en el chat del Centro de ayuda (confirmadas 22/12/2026 como se recomendaron)

- **D17a · Qué arreglos salen ahí.** **[Los mismos que en el panel, con las mismas reglas]** (lotes 1 y 2): la persona y
  sus permisos son los mismos (sesión del panel) y el servidor lo revisa todo.
- **D17b · Deshacer ahí.** **[Sí, igual que en el panel (24 h)]**.

### F23 · «Arreglar» en el chat del Centro de ayuda (22/12/2026) — hecha

```
  chat del Centro de ayuda (sesión del panel)            servidor
  ───────────────────────────────────────────            ──────────────────────────────────────────────────
  «no me llegan los avisos»  ───────────────────────▶   SupportAnswer: revisa con la empresa de la plática
                                                         la respuesta guarda sus tarjetas en fix_proposals
  tarjeta: Qué · Cambia · Deshacer  ◀────────────────   (con la ficha y la empresa, que NO salen)
  [Confirmar] (id de la tarjeta + opción) ──────────▶   ChatFixesController#confirm: su plática, su sesión,
                                                         sus permisos HOY en esa empresa → SupportFixRunner
  «Listo…» · [Deshacer] (24 h) ─────────────────────▶   #undo → bitácora con source «portal»
```

**Qué se hizo**
- `support_fix_proposals` ya no se salta el portal; la ficha guarda desde dónde se pidió (`source`) y la bitácora lo
  registra («portal» o «panel»).
- `PortalCommunity::SupportAnswer` junta las tarjetas de las herramientas y les pone la empresa de la plática; la
  respuesta las guarda en `portal_chat_messages.fix_proposals` (columna nueva). Al navegador van sin `payload` (la
  ficha) ni `account_id`: aquí la ficha ni siquiera sale, a diferencia del panel.
- `Public::Api::V1::Portals::ChatFixesController`: `POST /hc/:slug/chat/messages/:id/fixes/:fix_id/confirm`
  (`{ choice?, tz? }`) y `/undo`. Solo con la sesión del panel, solo una respuesta de soporte de SU plática, la tarjeta
  en el estado que toca; arma el `Assistant::Executor` con los permisos que la persona tiene HOY en esa empresa («Ya
  no tienes acceso a esa empresa» si la sacaron).
- `PortalChat.vue`: la tarjeta (Qué / Cambia / Deshacer, selector si hay que elegir, «Confirmar», luego el resultado
  y «Deshacer» con su hora límite), con el estilo del chat del portal; textos en `portal_community.ui.fix_*`.

**Pruebas:** `spec/controllers/public/api/v1/portals/chat_fixes_controller_spec.rb` (3): la tarjeta llega sin la ficha
ni la empresa; confirmar arregla, la bitácora dice «portal» y no sirve dos veces; se deshace y la plática lo recuerda;
otra persona, o quien ya no está en la empresa, no puede. `own_email_notices_spec.rb`: la prueba de D16b («en el portal
no salen») cambió a D17a. Asistente + soporte + Centro de ayuda + Soluciones: 481, 1 falla ajena ya conocida
(`assistant_portal_spec.rb:19`) y 5 previas de `articles_controller_spec`/`categories_controller_spec` públicos (fallan
igual sin esta rama). Compila. Sin navegador.

