# Centro de ayuda · Levantar un caso cuando el chat no sirvió — plan v1.0

Rama: `feat/centro_ayuda_comunidad` (sigue a la comunidad y al chat, PR #299 ya en develop).
Fecha: 21/12/2026. Estado: **D1–D8 confirmadas por el usuario el 21/12/2026, como se recomendaron**. En construcción.

---

## 1. Qué se pide

Cuando el visitante del portal dice que una respuesta del chat **no le sirvió** y ya se acabaron
los intentos de «volver a buscar», se levanta **un caso en Tickets** con lo que faltó, para que
alguien sepa qué hacer.

- Se prende o se apaga **por portal**, en Configuración › Comunidad.
- Se configura: **tipo de caso**, **interno o del cliente**, **agente**, **equipo**, **prioridad**.
- **Nunca antes de tiempo**: mientras al chat le queden intentos, no se levanta nada.

---

## 2. Cómo se ve la configuración

```
 Configuración › Comunidad
 ┌──────────────────────────────────────────────────────────────┐
 │ [x] Chat con IA en el portal                                 │
 │     Con 👎, volver a buscar:  [ 1 vez        ▾]              │
 │                                                              │
 │     [x] Levantar un caso cuando no le sirvió                 │
 │         Se levanta al acabarse los intentos, con lo que      │
 │         la persona dijo que faltó.                           │
 │                                                              │
 │         Tipo de caso      [ Soporte                ▾]        │
 │         El caso es        (•) Interno   ( ) Del cliente      │
 │         Solicitante       [ Ana López              ▾] ← solo interno
 │         Asignar a agente  [ Sin asignar            ▾]        │
 │         Asignar a equipo  [ Mesa de ayuda          ▾]        │
 │         Prioridad         [ Media                  ▾]        │
 └──────────────────────────────────────────────────────────────┘
   Si la cuenta no tiene Tickets prendido, la casilla sale
   apagada con el aviso «Tu cuenta no tiene Tickets activado».
```

**Interno o del cliente**

| | Interno | Del cliente |
|---|---|---|
| Para qué | El equipo arregla el artículo o la guía | Además se le contesta a la persona |
| Contacto | Ninguno (`origin: internal`) | Se busca o se crea por el correo confirmado |
| Solicitante | El agente que se elija en la configuración | El contacto |
| Conversación | No | No (ver ajuste de D7): el caso se liga al contacto de su correo |
| Folio al visitante | No se muestra | Sí: «Levantamos el caso F-0123» |

---

## 3. Cómo fluye

```
 Visitante pregunta ─► Chat contesta ─► 👎
                                        │
                     ¿quedan intentos?  │
                  ┌─────── sí ──────────┤
                  ▼                     │ no (o «no encontré otra respuesta»)
        vuelve a buscar ─► 👎 ... ──────┤
                                        ▼
                               👎 DEFINITIVO
                                        │
                     ¿caso prendido en el portal?
                     ¿esta pregunta ya tiene caso?  ── no aplica ──► nada (como hoy)
                                        │ sí aplica
                                        ▼
                         «¿Qué faltó?»  (ya existe)
                         ┌──────────────┴──────────────┐
                 escribe el motivo              no escribe nada
                         │                             │
                         ▼                             ▼
              se levanta el caso al          a los 10 min un job
              enviar el motivo               lo levanta sin motivo
                         └──────────────┬──────────────┘
                                        ▼
                     Cases::OrchestratorService
                       create_internal  ó  create_from_portal
                                        │
                     ┌──────────────────┼──────────────────┐
                     ▼                  ▼                  ▼
          la respuesta guarda   en el chat: «Lo pasamos  Reporte del chat:
          case_ticket_id        al equipo» / «Caso F-…»  liga al caso
```

**Qué lleva el caso**

```
 Título:  Centro de ayuda · «¿Cómo cambio el horario de la campaña?»
 Descripción:
   Pregunta del visitante ......... (texto)
   Qué faltó (su motivo) .......... (texto, o «No lo escribió»)
   Respuestas que no sirvieron .... intento 1, 2, … con los artículos citados
   Quién preguntó ................. nombre y correo (o usuario del panel en Dali)
   Portal y artículo abierto ...... ligas
```

---

## 4. Datos (borrador)

```
 portals.config['community']['case']        (jsonb, sin migración)
   enabled        true / false
   case_type_id   tipo de caso de la cuenta (obligatorio si enabled)
   mode           'internal' | 'customer'
   requester_id   agente solicitante (obligatorio si mode = internal)
   assignee_id    agente (opcional)
   team_id        equipo (opcional)
   priority       low | medium | high | urgent   (por defecto medium)

 portal_chat_messages                        (migración nueva)
   + case_ticket_id   bigint, FK → case_tickets ON DELETE nullify
                       en la PRIMERA respuesta de la cadena: «esta pregunta ya tiene caso»
```

Validaciones del portal: el tipo, el solicitante, el agente y el equipo tienen que ser de la
misma cuenta del portal; si Tickets no está prendido, no deja guardar `enabled: true`.

---

## 5. Fases

| Fase | Qué | Dónde |
|---|---|---|
| F0 | Configuración guardada y validada + sección en Comunidad | `PortalCommunity`, `EditPortalCommunity.vue`, i18n |
| F1 | Servicio que arma y levanta el caso (interno o del cliente), una vez por pregunta | `PortalCommunity::ChatCase` nuevo + migración |
| F2 | Disparo: 👎 definitivo + motivo, o job a los 10 min sin motivo | `ChatsController#rate/#try_again`, job nuevo |
| F3 | Aviso en el chat del portal + liga al caso en el reporte del chat | `PortalChat.vue`, `PortalChatReport.vue` |
| F4 | Pruebas (specs) y prueba en navegador con el portal prendido y apagado | spec + navegador headless |

---

## 6. Decisiones (confirmadas el 21/12/2026 como se recomendaron, entre corchetes)

- **D1 · Cuándo exactamente.** Al 👎 definitivo se espera el «¿Qué faltó?»; si no lo escribe,
  se levanta solo a los 10 min. **[Así]** — alternativa: levantarlo al instante y agregar el
  motivo como nota después.
- **D2 · Cuando el chat de plano no supo** (no encontró nada y por eso no hubo 👎): ¿también
  levanta caso? **[Sí, con la misma regla de esperar el motivo]**
- **D3 · Interno por defecto.** **[Interno]**: en el portal de Dali el visitante es un usuario de
  OTRA cuenta, así que no puede ser contacto; «Del cliente» se ofrece para portales de clientes.
  En el portal de Dali, ¿se esconde «Del cliente»? **[Sí]**
- **D4 · Uno por pregunta.** La cadena de intentos de una misma pregunta levanta un solo caso;
  además tope de **5 casos por visitante al día**. **[Así]**
- **D5 · Qué ve el visitante.** Interno: «Gracias, lo pasamos al equipo». Del cliente:
  «Levantamos el caso F-0123, te contactamos a tu correo». **[Así]**
- **D6 · Si después cambia a 👍.** El caso ya levantado **se queda** y se le agrega una nota
  «La persona después marcó que sí le sirvió». **[Así]** — no se cancela solo.
- **D7 · Del cliente, conversación.** Se reusa la bandeja «Portal» del User Portal
  (`portal.ensure_inbox!`) y su conversación abierta si existe. **[Así]**
  - **AJUSTE 21/12/2026 (al construir F1, falta confirmarlo con el usuario):** no se puede. El portal del Centro
    de ayuda (`Portal`) NO es el User Portal de Tickets (`CasePortal`): no tiene bandeja propia y
    `Cases::PortalTicketService` solo sirve con el segundo. Quedó así: el contacto se busca o se crea por el
    correo confirmado y el caso se liga a él **sin conversación**; el equipo le escribe desde el caso.
    Alternativa pendiente de decidir: abrir la conversación en la bandeja del widget del portal, si tiene uno.
- **D8 · Sin Tickets en la cuenta.** La casilla aparece apagada con aviso, no se esconde. **[Así]**

---

## 7. Riesgos y cuidados

- El portal de Dali vive en la cuenta 2 (dev): los casos caen en **esa** cuenta, no en la del visitante.
- Que un bucle de 👎/👍 no levante casos repetidos: la llave es `case_ticket_id` en la primera respuesta de la cadena.
- El job de 10 min revisa de nuevo que el caso siga prendido y que la respuesta siga en 👎 antes de crear.
- `Cases::RuleEngineService` corre al crear: las reglas de la cuenta pueden reasignar; se respeta.
- Textos visibles sin «Chatwoot» ni «osTicket»; español de México con tú.

---

## 8. Bitácora

### F0 · Configuración (21/12/2026) — hecha
- `PortalCommunity`: `community['case']` con `enabled, case_type_id, mode, requester_id, assignee_id, team_id,
  priority`; se limpia al guardar (modo y prioridad desconocidos → internal / medium; ids a número; en Dali
  siempre internal). Valida tipo activo, solicitante (si es interno), agente y equipo de la cuenta y Tickets
  prendido, **solo cuando cambia esta parte** (si después borran al agente o apagan Tickets, lo demás se sigue
  guardando y el caso simplemente no se levanta: `chat_case_enabled?`).
- Panel: Configuración › Comunidad, debajo de «volver a buscar»: casilla + tipo, interno/del cliente,
  solicitante, agente, equipo y prioridad (selects nativos). Sin Tickets, la casilla sale apagada con aviso (D8).
- El JSON del portal trae `tickets_available`.

### F1 · Servicio que levanta el caso (21/12/2026) — hecha
- Migración `portal_chat_messages.case_ticket_id` (FK nullify). Va en la primera respuesta de la cadena.
- `PortalCommunity::ChatCase`: `due?` (👎 definitivo, «no encontré otra» o el chat no supo; nada si ya tiene
  caso, si dijo 👍 o si falta calificar un intento más nuevo), `raise!` con candado y tope de 5 por visitante al
  día, título «Centro de ayuda · «pregunta»» y descripción con la pregunta, lo que faltó, las respuestas que no
  sirvieron con sus artículos, quién preguntó y la liga al reporte. Se escribe en el idioma principal del portal.
- Interno: `create_internal` con solicitante, agente, equipo y prioridad.
- Del cliente: **ajuste a D7** (ver decisiones): contacto por el correo confirmado (sin duplicar), caso
  `origin: web` sin conversación; prioridad, agente y equipo se aplican después del alta.
- D6: con 👍 después, nota interna en el caso; no se cancela.

### F2 · Disparo (21/12/2026) — hecha
- `ChatsController`: al contestar sin saber (D2), al calificar y al «no encontré otra» llama a
  `schedule_or_raise!`: con motivo lo levanta al momento; sin motivo agenda `PortalCommunity::ChatCaseJob`
  a los 10 min, que vuelve a revisar `due?` antes de crear.
- `rate` responde `case: { mode, folio }` (folio solo en el del cliente, D5); `show` responde `chat_case`.

### F3 · Aviso en el chat y liga en el reporte (21/12/2026) — hecha
- Portal: si el caso está prendido y el chat no supo, se abre «¿Qué faltó?» solo. Al levantarse el caso se
  avisa debajo de la respuesta («Gracias, se lo pasamos al equipo…» / «Levantamos el caso F-…»); al recargar,
  las respuestas con caso (`has_case`) muestran el aviso interno.
- Reporte del chat (panel): «Ver caso F-…» lleva al detalle del ticket.

### F4 · Pruebas (21/12/2026) — specs hechas; navegador PENDIENTE
- `spec/services/portal_community/chat_case_spec.rb` (9), `spec/controllers/public/api/v1/portals/chat_cases_spec.rb`
  (6), `spec/models/concerns/portal_community_spec.rb` (+3). Todo el Centro de ayuda: 80 ejemplos, 0 fallas.
- Fallas que NO son de esta rama: specs públicos de artículos/categorías dan 500 porque no existe
  `public/packs-test/manifest.json` en este servidor.
- Webpack de dev: «Compiled successfully» con los cambios.
- Falta: prueba en navegador (prender el caso en un portal de dev y calificar en el chat) — pide OK porque
  escribe en chatwoot_dev (configuración del portal y un caso real).

**Cómo pedírselo al Asistente / probarlo a mano:** Centro de ayuda › portal › Configuración › Comunidad ›
prender «Chat con IA» y «Levantar un caso cuando no le sirvió», elegir tipo y solicitante; en el portal
público preguntar algo que no esté, dar 👎 hasta que diga «¿Qué faltó?», escribir el motivo → aparece el aviso y
el caso en Tickets.
