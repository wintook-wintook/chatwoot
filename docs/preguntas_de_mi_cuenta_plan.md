# Preguntas sobre mi cuenta — plan corto

Versión 1.0 · 22/12/2026 · rama `feat/preguntas_de_mi_cuenta` (desde develop) · **solo plan**, D1–D4 por confirmar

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
- **D4 · Texto del aviso del foro.** **[Dos textos: «parece un problema de tu cuenta» (falla) y «esto es sobre tu
  cuenta» (pregunta)]**; o uno solo para ambos.

## Fases

| Fase | Qué | Depende de |
|---|---|---|
| F0 | `Support::AccountText` + specs de frases (cuenta / uso / errores de dedo) | D1, D2 |
| F1 | Chat: entra a modo cuenta y contesta preguntas de información + prompt; prueba con «¿cuáles son mis canales de whatsapp?» | D3 |
| F2 | Foro: aviso y marca con la regla nueva; los dos textos | D4 |

## Pruebas planeadas

- «Cuales son mis cales de whatsapp», «¿cuántas campañas tengo?», «mis agentes», «nuestras plantillas» → cuenta.
- «¿Cómo conecto mi WhatsApp?», «¿qué es una campaña?», «mi duda es sobre facturas» → artículos.
- Las frases de falla de siempre siguen entrando.
- Chat: con «¿cuáles son mis canales de whatsapp?» llama `support_check` (`channel`) y no busca artículos.
- Foro: aviso con el texto que toca (falla / pregunta) y marca en Moderación.
