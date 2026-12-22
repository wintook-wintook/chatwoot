# Plan · Agente de soporte dentro de Dali

Versión 1.1 · 22/12/2026 · rama `feat/agente_soporte` (desde develop e92715c91) · **solo plan, nada construido**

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

## 7. Seguridad

```
  ┌ Solo leer ────────── las revisiones nunca cambian nada; arreglar = el usuario en su pantalla
  ├ Sus permisos ─────── Access::Grant de ESA persona en ESA cuenta; lo que no ve, no existe para Dali
  ├ Sin datos de más ─── cuenta y agrupa; nombra a un cliente solo si el usuario lo nombró o es el del error
  ├ Registro de errores  sin contraseñas ni cuerpos completos; 14 días; solo lo ve su dueño (y soporte en un caso)
  ├ Cuenta elegida ───── en el portal vale para esa plática
  └ Bitácora ─────────── cada revisión queda anotada: quién, qué cuenta, qué revisó, cuándo
```

## 8. Decisiones (la recomendada en **[negritas]**)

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

## 9. Fases

| Fase | Qué | Cubre |
|---|---|---|
| **F0** | Base: `Assistant::SupportTools`, forma común de hallazgos, catálogo de errores traducidos, bitácora de revisiones. | — |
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

Orden pensado para que lo más pedido llegue primero: F1–F3 ya contestan la mayoría de los casos del día a día.

## 10. Riesgos

- **El modelo inventa la causa.** Solo cuenta hallazgos; sin hallazgo dice «no encontré la causa» y ofrece el caso.
- **Errores sin traducir.** Catálogo con los más comunes; lo desconocido se muestra tal cual y se anota.
- **Ruido en el registro de errores.** Se guardan solo respuestas de error de la API del panel, agrupadas por
  pantalla y acción; 14 días.
- **Costo.** Una o dos llamadas más al modelo por revisión; las revisiones son consultas locales salvo WhatsApp
  (pregunta a Meta).
- **Correos del sistema** (solo si D1 incluye código por correo).

## 11. Bitácora

- 22/12/2026 · v1.0: plan inicial (campañas, mensajes, canales, agente IA).
- 22/12/2026 · v1.1: 4 capas (tema, permisos, lo que salió en pantalla, falla nuestra) y tabla de cobertura del
  soporte diario; nuevo registro de errores por usuario y «probar sin guardar»; todos los canales; traza del agente
  IA; D9–D11 nuevas; fases reordenadas (F0–F11).
