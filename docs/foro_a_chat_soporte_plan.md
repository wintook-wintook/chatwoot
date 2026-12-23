# Del foro al chat de soporte — plan corto

Versión 1.0 · 22/12/2026 · rama `feat/foro_a_chat_soporte` (desde develop) · D1–D4 confirmadas como se recomendaron · **F0–F2 hechas** (plan completo)

## Qué se quiere

Si alguien escribe en el **foro** de un artículo (los comentarios públicos del Centro de ayuda de Dali) algo que suena
a **problema de su cuenta** («no me llegan los correos», «no puedo entrar», «mi campaña no sale»), el sistema le dice
**solo a esa persona** que eso se revisa en el **chat «Pregúntale»**, donde Dali sí revisa su cuenta sin que otros vean
sus datos, y le ofrece abrirlo con su pregunta ya escrita.

## Por qué no resolverlo en el foro

```
  FORO (comentarios del artículo)              CHAT «Pregúntale»
  ─────────────────────────────────            ─────────────────────────────────
  lo ve TODO el que entra (ya aprobado)        lo ve SOLO esa persona
  no pregunta de qué empresa                   pregunta la empresa si está en varias
  Dali no revisa cuentas                       Dali revisa, explica y ofrece «Arreglar» (F23)
  ⇒ responder ahí expondría datos de           ⇒ aquí sí
    una empresa («tu bandeja Ventas…»)
```

En `ayuda-dali` los dos ya piden la sesión del sistema (`PortalCommunity::Visitor.from_panel_session`); en los Centros
de ayuda de clientes se entra con el correo confirmado por código, y ahí **no hay revisión de cuentas** (es solo de Dali).

## Cómo funcionaría

```
  1. escribe en el foro: «no me llegan los avisos por correo»
         │
         ▼
  2. POST …/comments  (igual que hoy: se guarda pendiente de aprobar)
         │   + si es el portal de Dali, con sesión, el chat está prendido
         │     y el texto suena a problema (Support::ProblemText, el mismo del chat)
         ▼
  3. la respuesta trae  support_hint: true   (solo a quien lo escribió; no se guarda nada nuevo)
         │
         ▼
  4. debajo de SU comentario:
     ┌──────────────────────────────────────────────────────────────────────┐
     │ Esto parece un problema de tu cuenta. Para revisarlo sin que otros    │
     │ vean tus datos, pregúntale a Dali en el chat.     [Abrir el chat]     │
     └──────────────────────────────────────────────────────────────────────┘
         │  clic
         ▼
  5. se abre «Pregúntale» (como #preguntale) con su texto ya en la caja; él da «Enviar»
     → el chat de siempre: empresa, revisión, «Arreglar»…
```

## Qué se toca

| Pieza | Cambio |
|---|---|
| `Public::Api::V1::Portals::CommentsController#create` | agrega `support_hint` a la respuesta (no cambia cómo se guarda ni se aprueba) |
| `CommunityComment.vue` | el aviso con «Abrir el chat» debajo del comentario recién enviado |
| `portalHelpers.js` (`initializeChat`) | abre el chat al recibir el evento `hc:ask` (el mismo `setMode('chat')` de #preguntale) |
| `PortalChat.vue` | escucha `hc:ask` y pone el texto en la caja (sin enviarlo) |
| `config/locales/portal_community.{es,en}.yml` | dos textos: el aviso y el botón |
| specs | request: con/sin sesión, Dali/cliente, problema/pregunta de uso, chat apagado |

Sin migraciones. Sin llamadas a OpenAI (la detección es la misma lista de frases del chat).

## Decisiones (la recomendada en **[negritas]**)

- **D1 · El comentario.** **[Sigue su camino normal (pendiente de aprobar)]**; o retenerlo/no publicarlo cuando suena a
  problema de cuenta.
- **D2 · Al abrir el chat.** **[Su texto queda escrito y él da «Enviar»]** (ve qué manda); o enviarlo solo.
- **D3 · Dónde.** **[Solo en el Centro de ayuda de Dali]** (es el único donde el chat revisa cuentas); en los de clientes no.
- **D4 · Moderación.** **[En la lista para moderar, el comentario lleva la marca «Parece problema de cuenta»]** (para que
  el moderador no lo apruebe con datos sensibles sin darse cuenta); o nada.

## Fases

| Fase | Qué | Depende de |
|---|---|---|
| F0 | `support_hint` en la respuesta del comentario + specs | D1, D3 |
| F1 | Aviso y «Abrir el chat» con el texto escrito | D2 |
| F2 | Marca en Moderación | D4 |

## Pruebas planeadas

- Con sesión en `ayuda-dali` y chat prendido: «no me llegan los correos» → `support_hint: true`; «¿cómo creo una
  campaña?» → no.
- Sin sesión → igual que hoy (pide entrar). En un Centro de ayuda de cliente → nunca.
- Chat apagado en el portal → no hay aviso (no habría a dónde mandarlo).
- El comentario se guarda y modera igual que antes en todos los casos.

## Registro

### D1–D4 confirmadas (22/12/2026) como se recomendaron

### F0 · `support_hint` (22/12/2026) — hecha

- `PortalCommunity::SupportHint.show?(portal, visitor, texto)`: portal de Dali + sesión del panel + chat prendido +
  `Support::ProblemText.match?`. Queda en un servicio para reusarla en la marca de Moderación (F2).
- `CommentsController#create` responde `{ comment, support_hint }`. El comentario se guarda y modera igual (D1).
- **Ojo:** si el portal modera «después» (`moderation: after`), el comentario sale publicado al momento aunque suene a
  problema de cuenta (D1 lo deja así); la marca de F2 avisa al moderador.

**Pruebas** (`comments_controller_spec.rb` +4): problema de cuenta → aviso, y el comentario queda pendiente igual ·
pregunta de uso → sin aviso · chat apagado → sin aviso · Centro de ayuda de cliente → nunca (D3). 16, 0 fallas.

### F1 · Aviso y «Abrir el chat» (22/12/2026) — hecha

```
  PortalCommunity.vue                         portalHelpers.js            PortalChat.vue
  ───────────────────                         ────────────────            ──────────────
  create → support_hint: true
  aviso debajo del formulario + [Abrir el chat]
        │ clic: window 'hc:ask' { question } ──▶ setMode('chat')  ──┐
        └──────────────────────────────────────────────────────────┴─▶ onAsk: la caja con su texto
                                                                       (recortado al máximo); no se envía (D2)
```

- El aviso sale donde hoy sale «Tu comentario se publicará cuando lo aprueben», justo debajo de lo que escribió (el
  comentario se recarga de la lista, así que el aviso va junto al formulario y no dentro de la tarjeta del comentario).
- Textos `portal_community.ui.support_hint` y `support_hint_open` (es/en).
- Sin pruebas de componente: el Centro de ayuda no tiene specs de sus componentes (solo `portal.spec.js` y
  `portalTheme.spec.js`); el servidor quedó probado en F0. Compila (lint limpio). Sin navegador.

### F2 · Marca en Moderación (22/12/2026) — hecha

- El JSON de cada comentario en Moderación (`portal_comments/_comment.json.jbuilder`) trae `account_problem`
  (`PortalCommunity::SupportHint.problem?`): se calcula al listar, sin migración.
- `PortalCommunityModeration.vue`: etiqueta ámbar «Parece problema de cuenta» junto a «Marcado como solución», con la
  explicación al pasar el mouse («revisa que no traiga datos de su empresa antes de aprobarlo…»).
- La marca sale en **todos** los portales (al moderador le sirve en cualquiera); el aviso al que escribe sigue siendo
  solo en el de Dali (D3).

**Pruebas:** `portal_comments_controller_spec.rb` +1 (uno marcado y otro no). Comentarios públicos + Moderación: 25,
0 fallas. Compila. Sin navegador.

