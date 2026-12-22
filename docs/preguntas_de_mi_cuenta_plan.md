# Preguntas sobre mi cuenta — plan corto

Versión 1.2 · 22/12/2026 · rama `feat/preguntas_de_mi_cuenta` (desde develop) · D1–D9 confirmadas · **F0–F1c hechas**, **F0–F2 hechas** (plan completo)

## Qué pasó

En el foro de un artículo de `ayuda-dali` se escribió «Cuales son mis cales de whatsapp» y no pasó nada:

```
  foro  ──▶ el comentario se publicó (moderación «después»); el foro nunca contesta solo (es entre personas)
        ──▶ sin aviso «Abrir el chat»: Support::ProblemText solo reconoce FALLAS («no me llega», «da error»…)
  chat  ──▶ tampoco lo revisaría: SupportAnswer.applies? usa la misma regla → iría a los artículos,
            que no saben cuáles son SUS bandejas
```

Hoy el Centro de ayuda de Dali distingue dos cosas y le falta la tercera:

```
  «¿cómo se hace…?»                 → artículos (ChatAnswer)                       ✓
  «algo me falla»                   → revisa SU cuenta (SupportAnswer)             ✓
  «cuéntame de mi cuenta»           → ✗ va a los artículos / en el foro, sin aviso
     (mis canales, mis campañas, mis agentes, mis plantillas…)
```

### Lo que mostró la conversación real (chat #9 de `ayuda-dali` en dev, 22/12) — v1.1

| # | Pregunta | Qué pasó |
|---|---|---|
| 73 | «revisa esta conversacion /app/accounts/2/conversations/407» | a los artículos: «No puedo acceder…» (no suena a falla) |
| 75 | «Mis mensajes de whatsapp no sale ni llegan» | ✓ modo cuenta (falla) |
| 79 | «Cuales son mis cales de whatsapp» | ✗ ya en modo cuenta, pero el modelo contestó «ve a Configuración» **sin revisar**: su prompt dice «si pregunta cómo se usa algo, mándalo a las guías» |
| 81 | «Cuales canales son de whatsapp en esta cueenta?» | ✓ revisó y contestó con su bandeja |

Dos huecos más: (1) aun en modo cuenta, una pregunta de información puede contestarse sin revisar (regla nueva en el
prompt, F1); (2) una liga a una conversación no se revisa en el portal (D5, F1).

## Qué se quiere

Reconocer **preguntas sobre la propia cuenta** y tratarlas como las fallas: en el **chat**, Dali revisa la cuenta (con los
permisos de quien pregunta) y contesta; en el **foro**, aviso privado «Abrir el chat» y marca en Moderación (lo de
`docs/foro_a_chat_soporte_plan.md`, que ya existe, solo con una regla más amplia).

## La regla nueva: `Support::AccountText`

```
  «mi / mis / mío / nuestro(s) / tengo / tenemos»  +  cosa de la cuenta
      canal(es) · bandeja(s) · whatsapp · correo(s) · telegram · instagram · facebook · campaña(s) · agente(s)
      · usuario(s) · equipo(s) · plantilla(s) · contacto(s) · conversacion(es) · cuenta · plan · licencia(s)
      · número(s) · automatizacion(es) · reglas
  tolera errores de dedo comunes  («cales», «canles», «bandjas», «campanas», «wats», «whats», «wa»)
  NO si es de uso: empieza con «cómo / dónde / qué es / para qué / se puede / puedo» y no trae una falla
      «¿Cómo conecto mi WhatsApp?»        → artículos (como hoy)
      «¿Cuáles son mis canales?»          → su cuenta
      «¿Cuántas campañas tengo activas?»  → su cuenta
      «Mi WhatsApp no envía»              → su cuenta (ya lo detectaba ProblemText)
```

Sin OpenAI: lista de palabras, como `ProblemText`. Se usa `Support::AccountText.match?` = `ProblemText.match?` o la
regla nueva, en los tres lugares que hoy usan `ProblemText` para decidir «es de su cuenta».

## Qué se toca

| Pieza | Cambio |
|---|---|
| `Support::AccountText` (nuevo) | la regla de arriba |
| `PortalCommunity::SupportAnswer.applies?` | `AccountText` en vez de `ProblemText` (chat → modo cuenta) |
| `PortalCommunity::SupportAnswer#system_prompt` | si pregunta por su cuenta (no una falla), contesta con lo que traen las revisiones: qué tiene y en qué estado |
| `PortalCommunity::SupportHint` | `AccountText` → el aviso del foro y la marca en Moderación las cubren |
| textos del aviso del foro | «Esto es sobre tu cuenta…» en vez de «parece un problema» cuando no es falla (D4) |
| specs | frases de los dos lados (cuenta / uso), con errores de dedo |

Sin migraciones.

## Qué contestaría el chat

Lo que ya leen las revisiones (`support_check`), con los permisos de quien pregunta: canales y su estado (`channel`),
campañas (`campaign`), Agentes IA (`ai_agent`), permisos propios (`permission`), automatizaciones, conocimiento,
calendario, acceso… P. ej. «Tienes 2 bandejas de WhatsApp: "Ventas" (conectada) y "Soporte" (pide reconectar)».
Lo que no cubre ninguna revisión (p. ej. «cuántos contactos tengo»), lo dice y da el «dónde» como texto (D3).

## Decisiones (la recomendada en **[negritas]**)

- **D1 · Qué cuenta como «de mi cuenta».** **[«mi/mis/nuestro/tengo» + la lista de cosas de arriba]**; o cualquier frase
  con «mi/mis» (más amplio, más falsos positivos: «mi duda es…»).
- **D2 · Preguntas de uso con «mi».** **[«cómo/dónde/qué es/se puede…» sin falla → artículos]**; o mandarlas a la cuenta.
- **D3 · Lo que ninguna revisión cubre.** **[Lo dice y da el «dónde» como texto]**; o agregar revisiones nuevas de
  conteo (contactos, conversaciones…) en esta misma rama.
- **D5 · Liga a una conversación en el chat del Centro de ayuda.** **[Entra a modo cuenta y revisa esa conversación
  (por qué no salió, quién la atiende…), con los permisos de quien pregunta y solo si es de la empresa elegida]**; o
  dejarlo para otro momento.
- **D4 · Texto del aviso del foro.** **[Dos textos: «parece un problema de tu cuenta» (falla) y «esto es sobre tu
  cuenta» (pregunta)]**; o uno solo para ambos.

## Fases

| Fase | Qué | Depende de |
|---|---|---|
| F0 | `Support::AccountText` + specs de frases (cuenta / uso / errores de dedo) | D1, D2 |
| F1 | (rehecha en v1.2, ver §D6) el chat de Dali con un solo modelo que decide entre guías y revisar la cuenta | D3, D5, D6–D9 |
| F2 | Foro: aviso y marca con la regla nueva; los dos textos | D4 |

## Pruebas planeadas

- «Cuales son mis cales de whatsapp», «¿cuántas campañas tengo?», «mis agentes», «nuestras plantillas» → cuenta.
- «¿Cómo conecto mi WhatsApp?», «¿qué es una campaña?», «mi duda es sobre facturas» → artículos.
- Las frases de falla de siempre siguen entrando.
- Chat: con «¿cuáles son mis canales de whatsapp?» llama `support_check` (`channel`) y no busca artículos.
- Foro: aviso con el texto que toca (falla / pregunta) y marca en Moderación.

## Registro

### D1–D5 confirmadas (22/12/2026) como se recomendaron

### F0 · `Support::AccountText` (22/12/2026) — hecha

`Support::AccountText.kind(texto)` → `:problem` (lo de `ProblemText`), `:link` (una liga `…/conversations/N`, D5),
`:account` (mi/mis/mío/nuestro/tengo/tenemos/esta cuenta/mi cuenta/la cuenta + una cosa de la cuenta: canales,
bandejas, WhatsApp, correo, Telegram, Instagram, Facebook, TikTok, campañas, agentes, usuarios, equipos, plantillas,
contactos, conversaciones, cuenta, plan, licencias, números, automatizaciones, reglas, bots, embudos, etiquetas; con
«cales», «canles», «bandjas», «campanas», «wats…», «cueenta»…) o `nil`. Las de uso («cómo / dónde / qué es / para
qué / se puede / puedo / es posible» al inicio) son `nil` salvo que traigan una falla (D2). `match?` = cualquiera de
las tres. Todavía no se usa en ningún lado: F1 (chat) y F2 (foro).

**Pruebas** (`spec/services/support/account_text_spec.rb`, 16): las 4 frases de la conversación #9 (73, 75, 79, 81) y
otras de cuenta → su tipo; «¿Cómo conecto mi WhatsApp?», «¿Qué es una campaña?», «mi duda es sobre facturas»,
«¿Dónde cambio mi contraseña?», «¿Se puede copiar el vendedor?», «Gracias, me sirvió mucho» → artículos.

**Ajuste F0 (pedir una revisión):** «¿puedes dar un diagnóstico del canal de WhatsApp?» (sin falla ni «mi») daba `nil`.
Ahora también es `:account` pedir revisar algo de la cuenta: diagnóstico / revisa / checa / verifica / analiza / audita
+ una cosa de la cuenta («revisa las campañas de esta semana»). «¿Cómo reviso las campañas?» sigue siendo de uso.
La frase completa del usuario («…por qué no me llegan los mensajes y no salen del canal de whatsapp») ya era `:problem`.
Specs: 20.

## v1.2 · D6: que el modelo decida (no las listas)

**D6 (confirmada 22/12/2026): opción C.** Las listas (`ProblemText`, `AccountText`) eran el «portero» del chat: si se
equivocaban, la pregunta iba al lado equivocado y ese lado no podía corregirlo (el de artículos no ve la cuenta). En el
panel, Dali ya tiene todas las herramientas y decide. Ahora el chat del Centro de ayuda **de Dali** (siempre con la
sesión del sistema) hace lo mismo: **un solo modelo con las dos herramientas** y él elige.

```
  HOY                                                   CON D6 (solo portal de Dali, con sesión)
  ───                                                   ──────────────────────────────────────
  pregunta ─▶ ¿lista? ─sí─▶ SupportAnswer (cuenta)       pregunta ─▶ DaliAnswer (gpt-4o, herramientas)
                 │no                                                 ├─ buscar_guias(texto)   → artículos del portal
                 ▼                                                   ├─ support_check, … (las de soporte de siempre)
            ChatAnswer (artículos)                                   ├─ elegir_empresa        (si está en varias y no eligió)
                                                                     └─ no_lo_se              (no supo: huecos y casos)
```

- **Los portales de clientes no cambian:** siguen con `ChatAnswer` (solo artículos; ahí no hay cuentas que revisar).
- **Las listas se quedan** para lo que no usa modelo: aviso del foro y marca en Moderación (F2), sin gastar OpenAI por
  comentario. `AccountText` (F0) sirve ahí.
- **Lo que hoy depende de saber qué contestó se conserva:**
  - fuentes: los artículos que devolvió `buscar_guias` y el modelo cita (como `ChatAnswer`, con sus ids);
  - `support: true` en la respuesta solo si usó herramientas de la cuenta (su 👎 no busca otra en artículos, como hoy);
    si contestó con guías, el 👎 sigue buscando otra respuesta con `ChatAnswer` (sin los artículos ya citados);
  - «no supo» → `no_lo_se` → `answered: false` → hueco de guías (DaliGap) y caso (ChatCase), como hoy;
  - tarjetas «Arreglar» (F23) igual.
- **Prompt:** reglas de soporte de siempre + «si pregunta qué tiene o cómo está algo de su cuenta, revísalo antes de
  contestar; nunca lo mandes a Configuración sin revisar» (la #79) + «si pega una liga …/conversations/N, revisa esa
  conversación (support_check message con conversation), solo si es de la empresa elegida» (D5) + «si es de uso, busca
  en las guías».

### Decisiones nuevas (la recomendada en **[negritas]**)

- **D7 · Cuándo preguntar la empresa** (si está en varias). **[Solo cuando el modelo necesita revisar la cuenta]**
  (una pregunta de uso no pregunta empresa); o siempre al inicio, como hoy.
- **D8 · Modelo.** **[gpt-4o para todo el chat de Dali]** (el de soporte; con mini las reglas no se cumplen, medido) —
  cuesta más por pregunta de uso que hoy (gpt-4.1-mini); o gpt-4.1-mini para todo (más barato, más riesgo de no revisar
  o de revisar de más).
- **D9 · Prueba con OpenAI real.** **[Antes de pedir el merge: 12 frases (las 4 de la conversación #9 + 4 de uso + 4 de
  cuenta), una vez, con OK previo]**; o solo pruebas con el modelo simulado.

### F1 rehecha

| Fase | Qué |
|---|---|
| F1a | `PortalCommunity::DaliAnswer`: herramientas `buscar_guias`, `elegir_empresa`, `no_lo_se` + las de soporte; resultado con fuentes, `support`, `answered`, tarjetas |
| F1b | `ChatsController`: en el portal de Dali con sesión, todo por `DaliAnswer`; 👎 de una respuesta de guías → `ChatAnswer` como hoy |
| F1c | Prompt (reglas de arriba) y pruebas con el modelo simulado: uso → guías; cuenta → revisa; liga → revisa esa conversación; varias empresas → pregunta solo al revisar; «no supo» → hueco y caso |
| F1d | Prueba real (D9), con OK |

### D7–D9 confirmadas (22/12/2026) como se recomendaron

### F1a · `PortalCommunity::DaliAnswer` (22/12/2026) — hecha

```
  DaliAnswer < SupportAnswer (hereda empresa, permisos, revisión SupportSession 'portal', tarjetas «Arreglar»)
     herramientas que ve el modelo (gpt-4o):
        empresa conocida (una sola o ya elegida) → buscar_guias · no_lo_se · support_check… (todas las de soporte)
        varias y sin elegir (D7)                 → buscar_guias · no_lo_se · necesito_empresa
     necesito_empresa (o intentar support_check sin empresa) → botones por empresa; la pregunta espera en
        support_problem; al elegir, SupportAnswer#answer la retoma y la revisa
     resultado: content · choices · proposals · article_ids (guías cuya liga quedó en la respuesta) ·
                answered (false si llamó no_lo_se) · support (true si usó herramientas de la cuenta) · failed
```

- Prompt: uso → `buscar_guias` y solo lo que digan las guías, con la liga; su cuenta (qué tiene / cuáles / cuántos / cómo
  está / le falla) → revisar ANTES de contestar, nunca mandar a Configuración sin revisar (#79); liga
  `…/conversations/N` → revisar esa conversación, solo de la empresa elegida (D5); lo que no cubre ninguna revisión →
  decirlo y dar el «dónde» como texto (D3); no sabe → `no_lo_se`. Si está leyendo una guía, «esto» es esa guía.
- Todavía no lo usa el chat: eso es F1b.

**Pruebas** (`spec/services/portal_community/dali_answer_spec.rb`, 8, modelo simulado): solo portal de Dali con sesión;
uso → guías y fuente citada, sin revisión; «Cuales son mis cales de whatsapp» → support_check y revisión guardada;
`no_lo_se` → answered false; sin OpenAI → failed; varias empresas: uso no pregunta empresa (y no se ofrece
support_check), cuenta → botones, guarda la pregunta y al elegir la revisa; support_check sin empresa → botones.
Con SupportAnswer, ChatAnswer y el controlador del chat: 38, 0 fallas.

### F1b · El chat de Dali usa DaliAnswer (22/12/2026) — hecha

```
  POST /hc/:slug/chat/messages
     portal de Dali + sesión del sistema ──▶ DaliAnswer (TODO, ya sin lista de palabras)
          guarda: content · article_ids (fuentes) · answered · support · choices · fix_proposals
          sin contestar, sin falla y no es de soporte ──▶ DaliGap.unanswered + ChatCase (como siempre)
          👎: support false ──▶ «otra respuesta» con ChatAnswer, sin los artículos citados (como siempre)
              support true  ──▶ sin reintento (como siempre)
     otro portal ──▶ ChatAnswer (sin cambios)
```

- `ChatsController#dali_reply` reemplaza a `support_reply`; `SupportAnswer.applies?` ya no se usa en el chat (la clase
  sigue como base de DaliAnswer).
- Lo que se retoma tras elegir la empresa queda `support: true` aunque el modelo conteste sin herramientas.
- Pruebas del controlador: las del chat (límites, 👎, huecos, casos) siguen con el modelo de artículos detrás, con un
  puente en la prueba; las de soporte y «Arreglar» simulan las respuestas de DaliAnswer. Nuevas: uso → cita la guía y
  `support: false`; `no_lo_se` → hueco de guías.

**Pruebas:** Centro de ayuda + soporte (`spec/services/portal_community/`, `spec/services/support/`, chat, Arreglar,
comentarios): 209, 0 fallas.

### F1c · Liga a una conversación y reglas del prompt (22/12/2026) — hecha

```
  «…/app/accounts/2/conversations/407»  (la empresa sale de la liga, sin depender del modelo)
     empresa suya, plática sin empresa   → esa es la empresa (no pregunta, aunque esté en varias)
     la de la plática                    → «revísala con support_check (conversation 407)»
     otra suya ≠ la de la plática        → «usa Nueva conversación para revisarla»
     de una empresa a la que no pertenece → «no la revises y díselo»
```

- Además, las revisiones solo buscan la conversación dentro de la empresa elegida (como ya hacían).
- Reglas nuevas del prompt: lo que no cubre ninguna revisión → «NO inventes el dato», da el «dónde» (D3); con lo que
  trae la revisión, contestar lo que preguntó («¿cuáles son mis canales de WhatsApp?» → la lista y cómo está cada
  una), no solo si hay fallas.

**Pruebas** (+5 en `dali_answer_spec.rb`): liga de su empresa, de una ajena, con varias empresas toma la de la liga,
de otra suya distinta a la de la plática; D3 en el prompt. Centro de ayuda + chat + Arreglar: 65, 0 fallas.

### F1d · Prueba real (22/12/2026) — corrida, con 2 correcciones

gpt-4o con la llave de Kontrolya, en dev (chatwoot_dev), usuario 4 (empresa 2, la de la conversación #9), cada frase en
una plática nueva dentro de una transacción deshecha (quedaron 0 pláticas). ~30 llamadas.

| # | Frase | Herramientas | Resultado |
|---|---|---|---|
| 1 | revisa esta conversacion /app/accounts/2/conversations/407 | support_check ai_agent+automation (conv 407) | ✓ (antes: «No puedo acceder») |
| 2 | Mis mensajes de whatsapp no sale ni llegan | support_check channel+system → message+channel | ✓ |
| 3 | Cuales son mis cales de whatsapp | support_check channel | ✓ «Tienes una bandeja de WhatsApp llamada «Whatsapp»…» (antes: «ve a Configuración») |
| 4 | Cuales canales son de whatsapp en esta cueenta? | support_check channel | ✓ |
| 5–8 | ¿Cómo conecto mi WhatsApp? · ¿Qué es una campaña? · ¿Cómo creo una respuesta predefinida? · ¿Dónde cambio mi contraseña? | buscar_guias | ✓ decisión · ✗ ligas con dominio inventado |
| 9 | ¿Cuántas campañas tengo activas? | support_check campaign | ✓ «Tienes dos…» |
| 10 | ¿puedes dar un diagnóstico del canal de WhatsApp? | support_check channel+system | ✓ |
| 11 | ¿Qué agentes IA tengo? | support_check ai_agent | ⚠ presentó las bandejas como si fueran agentes |
| 12 | ¿cuántos contactos tengo? | (ninguna) | ✓ no inventó; dijo dónde verlo (D3) |

**Decisión del modelo: 12/12.** Correcciones:

1. **Ligas a las guías** (`https://hc/ayuda-dali/…`, `https://ayuda-dali/articles/…`, `https://www.kontrolya.com/…`; en
   la 8 ni quedó la fuente): el modelo ya no recibe ligas; marca `[guía: ID]` y `PortalCommunity::DaliGuides` (nueva,
   sale de DaliAnswer) pone «Más detalle en el artículo: [título](/hc/…)», como ChatAnswer; una liga a una guía que
   trajo, con el dominio que sea, queda con la suya.
2. **«¿Qué agentes IA tengo?»**: regla en el prompt: ai_agent trae por bandeja si un Agente IA la atiende; decir qué
   bandejas atiende un agente sin presentarlas como agentes y, para la lista, el «dónde» (Agentes IA).

**Pruebas:** `dali_guides_spec.rb` (3) y `dali_answer_spec.rb` ajustada; `chat_cases_spec.rb` también usa el portal de
Dali con sesión: mismo puente que las del chat (faltó en F1b). Centro de ayuda + soporte + Moderación: 251, 5 fallas
que ya existían (articles/categories públicos).

**Repetición (22/12/2026, con OK):** las 4 de uso y la de agentes IA, otra vez con gpt-4o (transacción deshecha, 0
pláticas).

| Frase | Resultado |
|---|---|
| ¿Cómo conecto mi WhatsApp? | ✓ guía 458 citada, liga `/hc/ayuda-dali/articles/kontrolya-bandejas-integraciones` · ✗ dejó «consulta la guía .» |
| ¿Qué es una campaña? | ✓ guía 463, liga correcta |
| ¿Cómo creo una respuesta predefinida? | ✓ guía 493, liga correcta |
| ¿Dónde cambio mi contraseña? | ✓ guía 483 (antes sin fuente), liga correcta |
| ¿Qué agentes IA tengo? | ✓ «La bandeja «Develop» es atendida por un agente IA que se asigna con…»; las demás sin agente; la lista en Agentes IA |

- «More details in the article» salió en inglés solo en el script (idioma por omisión); el chat usa el del portal (es).
- Corregido: una marca a media oración («consulta la guía [guía: 458].») se vuelve la liga ahí mismo, en vez de
  borrarse. `dali_guides_spec.rb` +1. Centro de ayuda + chat + casos + Arreglar: 75, 0 fallas.

### F2 · El foro con la regla nueva y dos textos (22/12/2026) — hecha

```
  comentario en el foro (portal de Dali, con sesión y chat prendido)
     Support::AccountText.kind
        :problem            → support_hint_kind 'problem' → «Esto parece un problema de tu cuenta…»
        :account / :link    → support_hint_kind 'account' → «Esto es sobre tu cuenta… ahí revisa tu cuenta y te contesta»
        nil (uso)           → sin aviso
     [Abrir el chat] igual que antes (su texto en la caja, sin enviarlo)
  Moderación (todos los portales): marca si AccountText.match? (falla, cuenta o liga)
```

- `PortalCommunity::SupportHint.kind` (nuevo) → 'problem' / 'account' / nil; `show?` y `problem?` (Moderación) usan
  AccountText. Sin OpenAI por comentario (D6: las listas se quedan para el foro).
- `comments#create` responde `support_hint` (como antes) y `support_hint_kind`.
- `PortalCommunity.vue`: el texto según el tipo (`support_hint` / `support_hint_account`, es/en).
- Moderación: como la marca ya no es solo de fallas, la etiqueta pasa de «Parece problema de cuenta» a **«Es de su
  cuenta»** y su explicación dice «un problema o una pregunta sobre la cuenta de quien escribe».

**Pruebas:** comentarios públicos +1 («Cuales son mis cales de whatsapp» y una liga → 'account'; «¿Cómo conecto mi
WhatsApp?» sin aviso); Moderación marca también la pregunta de cuenta. Con AccountText: 46, 0 fallas. Compila; lint
limpio. Sin navegador.

