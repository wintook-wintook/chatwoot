# Versiones de la ficha de los agentes 2.0 · Plan

Versión 1.3 · 29/12/2026 · rama `feat/versiones_ficha_agentes_2` (desde develop `15d54ceba`) · **D1–D5 confirmadas (29/12/2026) · V1 hecha; V2 y V3 retiradas: soporte no toca los agentes**

## 1. Qué se quiere

Cuando un cliente dice «mi agente contestó mal el martes», saber cómo estaba el agente **el martes**, no cómo está hoy.

## 2. Corrección: las versiones ya existen

El plan `soporte_configuracion_o_codigo_plan.md` y el propio investigador dicen que la ficha del 2.0 no guarda versiones. **Es falso.** Existe la
tabla `motor2_versions` desde el 16/11/2026, y la página del agente a medida ya tiene «Versiones» con «Volver a esta». Lo que falta es más chico:

| # | Hueco | Cómo se comprobó |
|---|---|---|
| 1 | El investigador no lee esas versiones y contesta «no guarda versiones» | `agent_sheet.rb`, corrido en la base de pruebas |
| 2 | Dali, al revisar «qué cambió hace poco», no ve los cambios de la ficha 2.0 | `changes.rb` solo lee las versiones del 1.0; corrido: lista vacía |
| 3 | Hay cambios que no dejan versión | tabla de abajo |
| 4 | Borrar por la API de agentes a medida un 2.0 con versiones truena | `InvalidForeignKey` en la base de pruebas; ese controlador no lo atiende |

**Qué deja versión hoy en un agente 2.0**

| Cambio | ¿Versión? |
|---|---|
| Guardar desde su página o su asistente, entrenador, restaurar, pasar a 2.0 | Sí |
| Cambiar el nombre u otra columna por la API del 1.0 | Solo en la tabla del 1.0 |
| Pasar sus citas a un tipo de cita (`Booking::Import`) | **No** |
| Prenderlo, apagarlo o cambiar las bandejas que atiende | **No**: la versión los deja fuera a propósito |
| Regresarlo a 1.0, archivarlo | **No** |
| Subir o quitar un archivo del agente | **No** |

Lo peor no es que falten: el siguiente guardado **los absorbe** y salen con otra fecha y a nombre de otra persona.

En `chatwoot_dev` no hay agentes 2.0 (33 agentes, todos 1.0), así que esto se prueba con casos armados. No sé cuántos hay en producción.

## 3. Cómo quedaría

```
  cualquier cambio del agente 2.0
  (página · asistente · entrenador · citas · prender · regresar a 1.0 · archivar)
                 │
                 ▼
        TrackingTemplate se guarda ──▶ ¿cambió algo que importa? ── no ──▶ nada
                                                │ sí
                                                ▼
                                   motor2_versions: ficha + estado
                                   (quién, cuándo, desde dónde)
                                                │
              ┌─────────────────────────────────┼──────────────────────────────┐
              ▼                                 ▼                              ▼
   Investigador: «el martes decía      Dali: «se guardaron cambios     Página del agente:
   9 a 18; el miércoles lo cambió»     en Vendedor el miércoles»       Versiones (ya existe)
```

### Pieza A · Que se lean

- `agent_version_at` contesta también en el 2.0: la ficha de ese día, el número de versión, cuándo se guardó y **qué cambió después**, campo por campo
  (`instructions`, `welcome`, `sources`, `answers.…`), con el antes y el después de los textos, recortados.
- Si el agente **cambió de motor** en medio, se busca en la tabla del motor que tenía ese día.
- `agent_turn` avisa cuando el agente cambió después del mensaje, para que el investigador mire la versión sin que se le ocurra.
- Dali incluye la ficha 2.0 en «qué cambió hace poco». Un mismo guardado que deja fila en las dos tablas cuenta una vez.
- Se quita el aviso falso y se corrige la prueba que lo daba por bueno (`agent_tools_spec.rb:79`).

### Pieza B · Que no falte ninguna

- La versión se registra al guardar el modelo, como ya hace el 1.0, y no en cada pantalla. Los formularios de hoy solo le dicen quién y desde dónde.
- La versión gana una parte `estado`: prendido, bandejas que atiende, motor, archivado y nombres de sus archivos. **Volver a una versión nunca toca el
  estado**: no prende, no apaga, no cambia bandejas ni repone archivos.
- Dos orígenes nuevos: `estado` (prender, apagar, archivar, cambiar de motor) y `system` (lo cambió el sistema).
- Los tres lugares que escriben sin avisar al modelo (`update_columns` de los kits de demostración: importar, limpiar y «sin predefinidas») la
  registran a mano.

### Pieza C · Borrar

La API de agentes a medida hace lo mismo que ya hacen los agentes listos: si el agente tiene historia, se archiva y no se borra.

## 4. Qué no cubre

- **Lo que está fuera del agente:** «Cómo habla tu empresa», el contenido de las fuentes (hojas, artículos, predefinidas) y la oferta de una campaña
  también cambian lo que contesta, y no tienen versiones aquí.
- **El contenido de un archivo:** se sabrá que se llamaba «folleto», no qué decía.
- **Lo ya perdido:** los cambios que no dejaron versión no se pueden recuperar.
- Un cambio guardado mientras el agente contestaba: con la fecha no se sabe cuál usó. Se avisa (ver D4).

## 5. Fases

| Fase | Qué | Lista cuando |
|---|---|---|
| **V1 · Leer** | Pieza A | con una ficha cambiada tres veces, contesta la de cada fecha y qué cambió; «qué cambió» la incluye |
| **V2 · No perder** | Pieza B | cada renglón de la tabla de la sección 2 deja una versión, con su autor, y restaurar no toca el estado |
| **V3 · Borrar** | Pieza C | borrar un 2.0 con versiones lo archiva sin error |
| **V4 · Medir** | Un caso nuevo en el banco: el horario estaba mal el día del mensaje y ya lo corrigieron | dice «configuración», cita la versión y no manda a corregir lo ya corregido |

V1 sirve sola. V1 a V3 no gastan OpenAI; V4 cuesta unos US$0.10 y se pide permiso antes.

## 6. Decisiones

| # | Pregunta | Opciones | Recomiendo |
|---|---|---|---|
| **D1** | ¿Dónde se registra la versión? | A: al guardar el modelo · B: agregarla en cada lugar que falta | **A**: con B, la próxima pantalla nueva la olvida |
| **D2** | ¿Prender, apagar y archivar dejan versión? | A: sí, con su origen · B: no | **A**: «dejó de contestar» suele ser esto. La lista de Versiones tendrá más renglones |
| **D3** | ¿Borrar un agente 2.0 con historia? | A: se archiva · B: se borra con sus versiones | **A**: igual que los agentes listos |
| **D4** | ¿Cómo se sabe qué versión usó un mensaje? | A: por la fecha · B: guardar el número en cada respuesta | **A** por ahora: no toca el motor que contesta a clientes |
| **D5** | ¿Mostrar «Versiones» también en los agentes listos? | A: no en este plan · B: sí | **A**: ya se guardan; solo falta la pantalla y puede ir aparte |

## 7. Riesgos

| Riesgo | Cómo se cuida |
|---|---|
| Que registrar la versión impida guardar el agente | Prueba con dos guardados al mismo tiempo (el número de versión es único) |
| Que la primera vez que se guarde cada agente deje una versión «sin cambios» por el `estado` nuevo | Se compara solo lo que la versión anterior ya tenía |
| Que restaurar una versión prenda un agente | `estado` va aparte y restaurar lo ignora; con su prueba |
| Datos personales en la ficha | Lo que lee el investigador sale tapado, como hoy |
| Que la tabla crezca | Solo se guarda si algo cambió. Los agentes de campaña se guardan seguido: se mide en V2 |

## 8. Al desplegar

**Sin migración**: la tabla ya existe y el estado va dentro de la versión. Reiniciar Puma y Sidekiq.

## 9. Registro

29/12/2026 · Plan escrito. Se midió en la base de pruebas; no se cambió código.

### V1 · Leer (29/12/2026) — hecha

- **Qué se hizo:** `Support::Investigator::SheetVersions` (nueva); `agent_version_at` contesta en los dos motores; `agent_turn` avisa si la ficha
  cambió después del mensaje; «qué cambió hace poco» de Dali incluye la ficha 2.0.
- **Cómo funciona:** se toma la última versión guardada antes de la fecha. Trae la ficha de ese día, qué cambió hasta hoy (antes y después) y en qué
  versión se tocó cada campo. Antes de «Pasar a 2.0» contesta con el Entrenamiento.
- **Si algo no se sabe, lo dice:** cambios que ninguna versión registró, fechas anteriores a la primera versión, y una versión guardada mientras el
  agente contestaba.
- **Un seguro que no estaba en el plan:** si la ficha cambió después del mensaje, «es del código» y «fue la IA» no se aceptan hasta que el
  investigador lea la versión de ese día. Antes se daba por sana la ficha de hoy.
- **Límite:** si el agente regresó a 1.0, no se sabe cuándo. Lo resuelve V2.
- **Pruebas:** 5 del investigador y 1 de Dali. Soporte, Dali, motor 2.0 y Centro de ayuda: 1,428, con 7 fallas ajenas: 6 de
  Dialogflow y CSML, que también fallan sin este cambio, y `event_tools_spec.rb:25`, que falla a veces (pasó 9 de 9 al repetirla). No se ha probado con el modelo real (V4).
- **Cómo pedírselo a Dali:** «¿qué cambió en mi agente esta semana?».

### V2 y V3 · Retiradas (29/12/2026)

El usuario no quiere que soporte cambie los motores ni el guardado de los agentes. V2 llegó a programarse y se retiró sin commit; V3 no se empezó.
Queda V1, que solo lee. Consecuencia: los cambios de la sección 2 que no dejan versión siguen sin dejarla; cuando la ficha de hoy no coincide con
la última versión, el investigador lo dice.
