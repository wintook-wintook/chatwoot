# Plan · Agente de soporte dentro de Dali

Versión 1.0 · 22/12/2026 · rama `feat/agente_soporte` (desde develop e92715c91) · **solo plan, nada construido**

## 1. Qué se quiere

Hoy Dali **explica** el sistema con las guías. Se quiere que además **revise** cuando algo no funciona:

> «los mensajes de mi campaña no salen» · «¿tengo configurados canales de WhatsApp?» · «¿mi correo sí funciona?»

El agente de soporte pregunta lo que le falta («¿cuál campaña?»), revisa los datos **de la cuenta de quien
pregunta**, explica la causa en palabras sencillas y qué hacer; si no se resuelve, levanta un caso a soporte
con lo que encontró.

Funciona en dos lugares, con **el mismo cerebro y las mismas herramientas**:

```
          ┌──────────────────────────── Agente de soporte ────────────────────────────┐
          │  entender el problema → preguntar lo que falta → revisar → explicar → caso │
          │  herramientas de SOLO LECTURA: campañas · mensajes · canales · agentes IA  │
          └───────────────▲─────────────────────────────────────────▲──────────────────┘
                          │                                         │
     Dali dentro del sistema (panel)                 Chat del Centro de ayuda «Guías de Dali»
     ya sabe quién es, su cuenta y permisos          sabe quién es por su sesión; pregunta
                                                     de cuál empresa si tiene varias
```

## 2. Lo que ya existe (y se reutiliza)

| Pieza | Dónde | Para qué sirve aquí |
|---|---|---|
| Identidad en el chat de Dali | `PortalCommunity::Visitor.from_panel_session` | El chat del portal de Dali **ya exige sesión del sistema** (cookie `cw_d_session_info`, mismo dominio, token validado). Sin sesión no deja preguntar (`error: 'identify'`). |
| Permisos por persona | `Access::Grant.for(account_user)` | Lo que ve un agente vs un administrador, «solo lo suyo», áreas. |
| Dali con herramientas | `Assistant::Chat` + `Assistant::Tools` (≈ 30 familias) | El motor que llama funciones; aquí se suma una familia nueva. |
| Chat del portal | `PortalCommunity::ChatAnswer` | Hoy contesta SOLO con artículos. Se le agrega el desvío a soporte. |
| Salud de WhatsApp | `Whatsapp::HealthCheckService` (PR #225) | R0–R9: token, webhook, número, límite, envíos fallidos… con `status` y `action`. |
| Canales desconectados | `Reauthorizable` (correo, WhatsApp, Facebook, Instagram, TikTok) | `reauthorization_required?`, `authorization_error_count`. |
| Mensajes fallidos | `messages.status = failed` + `external_error` | El error del proveedor, para traducirlo. |
| Campañas | `TrackingCampaign` (+ `entries`) | `status`, `paused_at/paused_reason`, `scheduled_for/ends_at`, `respect_working_hours`, `daily_cap`, `touches`; cada contacto con `status` y `reason`. |
| Casos desde el chat | `PortalCommunity::ChatCase` (PR #300) y `propose_create_case` de Dali | Para escalar con el diagnóstico adjunto. |

## 3. Cómo funciona una conversación

```
 Usuario: "los mensajes de mi campaña no salen"
   │
   ▼
 ① ¿Es de SU cuenta?  (no es "cómo se hace…" sino "no me funciona…")
   │   no → contesta con las guías, como hoy
   ▼ sí
 ② ¿Quién es?  panel: ya se sabe · portal: su sesión (si no, «Inicia sesión para revisar tu cuenta»)
   │
   ▼
 ③ ¿De qué empresa?  una → esa · varias → [Kontrolya] [Grúas del Norte]   (D2)
   │
   ▼
 ④ ¿Qué falta para revisar?  pregunta con SUS opciones, no con texto libre
   │     "¿Cuál campaña?"  [Promo diciembre · activa] [Cobranza · pausada]
   ▼
 ⑤ Revisa (solo leer) ──► resultado estructurado: { hallazgos: [ {estado, qué, por qué, qué hacer, dónde} ] }
   │
   ▼
 ⑥ Explica en palabras sencillas + liga a la pantalla + liga a la guía
   │
   ├── lo arregla el usuario → "Ve a Campañas › Promo diciembre › Reanudar"
   └── no se resolvió / falla del sistema → "¿Levanto un caso a soporte?" → caso con el diagnóstico (D6)
```

## 4. Las revisiones (herramientas de solo lectura)

Cada revisión regresa hallazgos con la misma forma, así el modelo solo los cuenta (no inventa):

```
{ check: 'campaign', target: 'Promo diciembre',
  findings: [ { status: 'fail', title: 'La campaña está pausada',
                detail: 'Se pausó el 18/12 porque «sin saldo de mensajes»', action: 'Reanudar',
                where: 'Campañas › Promo diciembre' } ] }
```

| Revisión | Pregunta del usuario | Qué mira |
|---|---|---|
| **S1 · Canales** | «¿qué canales tengo?», «¿mi correo funciona?», «no me llegan mensajes» | Bandejas de la cuenta (las que la persona ve): tipo, desconectada (`reauthorization_required?`), errores de conexión, último mensaje recibido y enviado; en WhatsApp Cloud, el `HealthCheckService` completo. |
| **S2 · Mensajes no enviados** | «no salen mis mensajes», «a este cliente no le llegó» | `messages` fallidos de los últimos N días (por bandeja, campaña o contacto), agrupados por error y **traducidos** (plantilla rechazada, fuera de la ventana de 24 h, número sin WhatsApp, límite de Meta, token vencido…). |
| **S3 · Campaña** | «mi campaña no envía», «¿por qué solo salieron 20?» | Estado, pausa y motivo, fecha programada/fin, horario laboral, tope diario, contactos por estado (pendientes, enviados, fallidos, detenidos y por qué), bandeja de la campaña (→ S1) y fallidos (→ S2). |
| **S4 · Agente IA** | «mi agente no contesta» | Bandeja con agente asignado, agente activo, llave de OpenAI / días de IA, última respuesta y errores recientes. |
| **S5 · Cuenta** | «¿tengo el módulo…?», «¿por qué no puedo…?» | Ya existe (`account_status`): módulos, IA, almacenamiento. Solo se conecta. |

Orden propuesto: **S1 → S2 → S3** (lo que más se pregunta), luego S4. S5 ya está.

## 5. Seguridad

```
  ┌ Solo leer ────────── las revisiones nunca cambian nada; arreglar = el usuario en su pantalla
  ├ Sus permisos ─────── Access::Grant de ESA persona en ESA cuenta (un agente no ve lo de administrador;
  │                      «solo lo suyo» se respeta; las bandejas que no ve, no existen para él)
  ├ Sin datos de más ─── no muestra teléfonos/correos de clientes salvo el que la persona nombró
  ├ Cuenta elegida ───── en el portal, la empresa elegida vale para esa plática (no se cambia a media plática)
  └ Registro ─────────── cada revisión queda anotada: quién, qué cuenta, qué revisó, cuándo
```

## 6. Decisiones (cada una con la recomendada en **[negritas]**)

- **D1 · ¿Quién puede usarlo en el Centro de ayuda?** **[Solo quien tiene sesión en el sistema]** (ya es así en el
  portal de Dali) · o también con código por correo. *Nota: el código por correo depende de que salgan los
  correos del sistema, y hoy en este servidor no salen (diagnóstico en la rama pausada `diag/revision_correos`).*
- **D2 · Varias empresas.** **[Pregunta de cuál con botones; si solo tiene una, no pregunta]** · o usar la última
  que abrió en el panel.
- **D3 · ¿Qué ve un agente que no es administrador?** **[Lo mismo que ve en su pantalla]** (sus bandejas, sus
  campañas si tiene el área) · o solo administradores pueden pedir revisiones.
- **D4 · ¿Por cuánto tiempo hacia atrás?** **[7 días por omisión; hasta 30 si lo pide]**.
- **D5 · ¿Dónde vive en el panel?** **[En el mismo chat de Dali, sin botón nuevo]**: Dali decide cuándo revisar ·
  o un modo «Soporte» aparte.
- **D6 · Escalar.** **[Propone el caso y el usuario confirma]**; el caso va a la cuenta de Kontrolya (soporte)
  con la empresa, quién pregunta, lo que dijo y los hallazgos · o se crea solo cuando la revisión no encontró la
  causa.
- **D7 · Datos de clientes en las respuestas.** **[Solo cuenta y agrupa; nombra a un cliente solo si la persona lo
  nombró]** · o lista los contactos afectados.
- **D8 · Modelo de IA.** **[gpt-4o en el portal y el que ya usa Dali en el panel]** (gpt-4o-mini no sigue bien las
  reglas, ver memoria de KBase).

## 7. Fases

| Fase | Qué | Prueba |
|---|---|---|
| **F0** | Base: `Assistant::SupportTools` (familia nueva), forma común de hallazgos, catálogo de errores traducidos, registro de revisiones. | specs de forma y permisos |
| **F1** | S1 Canales (incluye WhatsApp HealthCheck y canales desconectados). | specs por tipo de canal |
| **F2** | S2 Mensajes no enviados + traducción de errores de Meta/correo. | specs con errores reales de dev |
| **F3** | S3 Campañas (usa S1 y S2). | specs: pausada, fuera de horario, tope, sin pendientes |
| **F4** | Dali en el panel: reglas del prompt (cuándo revisar, preguntar con opciones, nunca inventar causas). | pila de preguntas reales |
| **F5** | Centro de ayuda: el chat detecta «de mi cuenta», elige empresa (D2) y pasa a soporte con el `Grant` de esa persona. | specs del controlador + pila |
| **F6** | Escalar a caso con el diagnóstico (D6). | specs |
| **F7** | S4 Agente IA. | specs |
| **F8** | Prueba real en dev con cuentas de prueba (con OK). | — |

## 8. Riesgos

- **El modelo inventa la causa.** Mitigación: solo cuenta los hallazgos de la herramienta; si no hay hallazgo,
  dice «no encontré la causa» y ofrece el caso.
- **Errores de Meta sin traducir.** Mitigación: catálogo con los códigos más comunes; lo desconocido se muestra
  tal cual y se anota para agregarlo.
- **Costo.** Cada revisión es una o dos llamadas más al modelo; las revisiones mismas son consultas locales (salvo
  el HealthCheck de WhatsApp, que pregunta a Meta).
- **Correos del sistema** (solo si D1 incluye código por correo).

## 9. Bitácora

- 22/12/2026 · v1.0 del plan. Esperando revisión de D1–D8.
