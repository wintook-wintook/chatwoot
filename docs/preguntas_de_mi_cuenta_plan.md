# Preguntas sobre mi cuenta — plan corto

Versión 1.1 · 22/12/2026 · rama `feat/preguntas_de_mi_cuenta` (desde develop) · D1–D5 confirmadas como se recomendaron · **F0 hecha**, sigue F1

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
| F1 | Chat: entra a modo cuenta y contesta preguntas de información; regla del prompt «revisa antes de contestar»; liga a una conversación → revisión de esa conversación; prueba con las frases de la conversación #9 | D3, D5 |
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

