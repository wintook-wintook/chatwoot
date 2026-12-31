# Cambio de modelos de OpenAI — plan

Versión 1.0 · 31/12/2026 · **M0 terminada; M1 terminada (Luna, elegido el 31/12/2026); sigue M2** · D1–D8 confirmadas (31/12/2026), como se recomendaron
Rama: `feat/cambio_modelos_openai` (sale de develop)

## 1. Qué pasa y para cuándo

OpenAI deja de atender estos modelos ([lista oficial](https://developers.openai.com/api/docs/deprecations), consultada el 31/12/2026):

| Fecha | Modelos | Qué pasa aquí |
|---|---|---|
| **Ya apagados** (23/10/2026) | `gpt-3.5-turbo`, `gpt-4-turbo` | Todavía se pueden elegir en el selector del bot. Una bandeja que los tenga ya no contesta |
| **14/01/2027** | `gpt-4o`, `gpt-4o-mini`, `gpt-4.1`, `gpt-4.1-mini` | **Casi toda la IA del sistema**, incluidos los agentes que atienden clientes |
| 26/02/2027 | `whisper-1`, `gpt-4o-mini-transcribe` | Dictado y notas de voz |

`text-embedding-3-small`, `gpt-5.4-mini` y `gpt-6.2-sol` no están en la lista.

```
  31 dic ──── 4 ene ─────────── 8 ene ────── 12 ene ──── 13 ──── 14 ene
  plan        medir y Dali      agentes de   lo demás    holgura  OpenAI apaga
              Soporte           clientes     y despliegue         gpt-4o y 4.1
```

Son **8 días hábiles** (del 4 al 13 de enero).

## 2. Quién usa qué

| Parte | Modelo hoy | Dónde | Riesgo si no se cambia |
|---|---|---|---|
| **Dali Soporte** · plática con cuenta | `gpt-4o` | `portal_community/support_answer.rb`, `dali_answer.rb`, `dali_still_there.rb` | Dali deja de contestar |
| Dali Soporte · solo guías | `gpt-4.1-mini` | `portal_community/chat_answer.rb` | Igual, a visitantes |
| Dali Soporte · investigador | `gpt-6.2-sol` | `support/investigator/model.rb` | Ninguno |
| **Agentes 2.0, Seguimiento IA, juez y entrenador** | `gpt-4.1-mini` | `ai_models.rb` (AGENTS, REVIEW) | **Clientes sin respuesta** |
| **Agentes a medida (Seguimientos)** | el de su bandeja; si no, `gpt-4o-mini` | `contact_trackings/engine_config.rb` y 12 llamadas directas | **Clientes sin respuesta** |
| Base de Conocimiento, hojas y bases de datos | `gpt-4.1-mini`, `gpt-4o-mini` | `knowledge_base/selector.rb`, `sheet_query_service.rb`, `external_db/` | Respuestas sin datos |
| Dali del sistema | `gpt-4o-mini` | `ai_models.rb` (DALI) | El panel sin asistente |
| Constructor de CRM | `gpt-4.1` | `ai_models.rb` (BUILDER) | No arma cuentas |
| Asistente de Agentes IA y ficha | `gpt-4o` | `contact_trackings/assistant/`, `ficha/` | No crea ni revisa agentes |
| Respuestas predefinidas (revisar y corregir) | `gpt-4o` | `canned_responses/` | No revisa |
| Casos, campañas, prospección, resumir y redactar | `gpt-4o-mini` | `cases/ai/`, `tracking_campaigns/`, `openai_base_service.rb` | Sin ayudas de IA |
| Selector de la integración | 4 modelos, todos apagados para el 14 | `config/integration/apps.yml` | Solo ofrece modelos muertos |

En la base de desarrollo hay 5 integraciones guardadas con estos modelos. **En producción hay que contarlas**: no se ve desde aquí.

## 3. Por qué no basta cambiar el nombre

| Los modelos nuevos… | Y aquí… |
|---|---|
| `gpt-6.2-sol` usa herramientas **solo por la API de Responses** | todo, menos el investigador, usa Chat Completions |
| `gpt-6-luna` y `gpt-6.1-terra` aceptan herramientas en Chat Completions **con el razonamiento apagado** (`none`) | es lo que permite un cambio rápido |
| Ninguno acepta `max_tokens`: se llama `max_completion_tokens` | 81 archivos mandan `temperature` o `max_tokens` |
| Solo aceptan `temperature` con el razonamiento apagado | igual |
| Lo que razonan cuenta como salida | hay topes de 120 a 300 tokens: la respuesta saldría cortada o vacía |

## 4. Cómo se haría

Un solo lugar traduce la llamada. Quien llama no cambia: ni sus instrucciones, ni sus reglas, ni su lógica.

```
   Dali Soporte     Agentes      Dali del sistema     Casos, hojas…
        │              │                │                  │
        └──────────────┴───────┬────────┴──────────────────┘
                               ▼
                  ┌─────────────────────────┐        ┌──────────────┐
                  │  Traductor (nuevo)      │ ◀───── │ Super Admin  │
                  │  · qué modelo toca      │        │ modelo de    │
                  │  · quita lo no admitido │        │ Dali Soporte │
                  │  · ajusta el tope       │        └──────────────┘
                  └──────┬───────────┬──────┘
             con herramientas     sin herramientas, o
             y razonando          Luna y Terra sin razonar
                         ▼           ▼
                   /v1/responses   /v1/chat/completions
```

- **Un modelo apagado guardado en una bandeja se cambia solo por su reemplazo** al momento de llamar. Nadie tiene que volver a guardar su integración.
- **Si la llamada falla por el modelo**, queda en el registro con su causa, para que se vea en vez de quedarse callado.

## 5. Con qué reemplazar

Dólares por millón de tokens (entrada / salida). Es lo que se va a **medir**, no una elección cerrada.

| Hoy | Precio | Candidatos | Precio |
|---|---|---|---|
| `gpt-4o` en Dali Soporte | 2.50 / 10 | **`gpt-6.2-sol`** · `gpt-6.1-terra` · `gpt-6-luna` | 2 / 10 · 1 / 5 · 0.10 / 0.50 |
| `gpt-4.1-mini` en agentes | 0.40 / 1.60 | **`gpt-6-luna`** · `gpt-6.1-terra` | 0.10 / 0.50 · 1 / 5 |
| `gpt-4o-mini` | 0.15 / 0.60 | **`gpt-6-luna`** | 0.10 / 0.50 |
| `gpt-4.1` en el Constructor | 2 / 8 | **`gpt-6.2-sol`** | 2 / 10 |
| `gpt-4o` en Asistente, ficha y predefinidas | 2.50 / 10 | **`gpt-6.2-sol`** | 2 / 10 |

OpenAI recomienda `gpt-6-luna` como reemplazo de los cuatro. Para Dali Soporte propongo probar también Sol, porque diagnostica y no solo contesta.

## 6. Fases

| Fase | Qué | Cuándo | Lista cuando |
|---|---|---|---|
| **M0** | Probar qué acepta cada modelo y **guardar cómo contesta hoy `gpt-4o`**, que después ya no se podrá medir | lun 4 | hay una tabla de qué admite cada uno y la medición de hoy |
| **M1** | Dali Soporte: traductor, modelo en Super Admin y comparación de los 4 modelos | lun 4 – mié 6 | contesta igual o mejor que hoy; eliges con los números |
| **M2** | Agentes que atienden clientes y Base de Conocimiento: **solo el modelo** | jue 7 – vie 8 | sus pruebas y sus pláticas de ejemplo salen igual o mejor |
| **M3** | Dali del sistema, Constructor, casos, campañas, Asistente y selector de la integración | lun 11 – mar 12 | no queda ningún modelo apagado en uso |
| — | Desplegar en producción y revisar | **a más tardar mar 12** | miércoles 13 de holgura |
| **M4** | Voz (antes del 26/02), precios del tablero de consumo y aviso cuando un modelo tenga fecha de apagado | después del 14 | |

**Red de seguridad:** el martes 12, lo que no se haya medido pasa a `gpt-6-luna` sin razonar. Es mejor un modelo poco probado que ninguno.

## 7. Qué se mide

Cada modelo con los mismos casos, dos veces:

- **Aciertos:** ¿dio la causa correcta?, ¿inventó algo?, ¿usó la revisión que tocaba?
- **Tiempo:** cuánto tarda en contestar. Hoy Dali espera máximo 45 segundos por cada llamada.
- **Costo por plática**, con lo que razona incluido.
- **Instrucciones:** si un modelo falla por cómo está redactada una regla, se anota y se te pregunta antes de cambiarla.

## 8. Riesgos

| Riesgo | Qué se hace |
|---|---|
| Un agente de un cliente contesta distinto | medir antes; por bandeja se puede regresar mientras `gpt-4o` siga vivo |
| Contesta más lento | esfuerzo de razonamiento bajo o apagado en lo que habla con clientes |
| Respuestas cortadas o vacías | el traductor sube el tope cuando el modelo razona |
| Clientes que pagan con su propia clave | su costo cambia: avisarles |
| Producción tiene otra configuración | contar allá las integraciones antes de desplegar |
| Otras ramas sin mezclar que usan `gpt-4o` | revisarlas al traer develop |

## 9. Decisiones

Todas confirmadas el 31/12/2026, con lo que va en **[negritas]**.

- **D1 · Orden.** **[Dali Soporte, agentes de clientes, lo demás]**; o primero los agentes de clientes.
- **D2 · Motores de agentes IA.** Pediste no tocarlos. **[Cambiar solo el modelo y la forma de llamarlo, sin mover su lógica ni sus instrucciones]**; o no tocarlos, y dejan de contestar el 14.
- **D3 · Modelo de Dali Soporte.** **[El que gane la medición; si empatan, el más barato]**; o Sol directo.
- **D4 · Dónde se elige.** **[Super Admin, solo para Dali Soporte; lo demás en un solo archivo]**; o todo en Super Admin.
- **D5 · Bandejas con un modelo apagado.** **[Se cambian solas por su reemplazo]**; o cada quien lo cambia a mano.
- **D6 · Selector de la integración.** **[«Rápido» (Luna) y «Más capaz» (Sol)]**; o los nombres técnicos.
- **D7 · Gasto en mediciones.** **[Tope de US$5 en total: 0.10 en M0, 2.90 en M1 y 2.00 en M2]**; o el que digas.
- **D8 · Claude como opción.** **[Después del 14 de enero; el traductor deja el lugar listo]**; o medirlo de una vez en M1, que necesita una clave de la API de Claude.

## 10. Lo que necesito de ti

- En producción, correr un conteo de integraciones con modelos apagados (te paso el comando, solo lee).
- Desplegar a más tardar el **martes 12 de enero**.

## 11. Registro

### M0 · Qué acepta cada modelo (31/12/2026)

Medido con llamadas reales; costó US$0.0035. Los tres modelos viejos todavía contestan.

| Se manda… | Luna | Terra | Sol |
|---|---|---|---|
| `max_tokens` | no | no | no |
| `max_completion_tokens` | sí | sí | sí |
| `temperature` razonando | no | no | no |
| `temperature` sin razonar | sí | sí | no se puede apagar |
| Respuesta en JSON | sí | sí | sí |
| Herramientas en Chat Completions, sin razonar | **sí** | **sí** | no |
| Herramientas en Responses | sí | sí | **sí** |

- **Lo que simplifica:** para Luna y Terra basta cambiar el modelo, el nombre del tope y apagar el razonamiento. La API de Responses solo hace falta para Sol, o para
  que Luna y Terra razonen con herramientas. OpenAI dice que Terra la necesita siempre; en la prueba aceptó herramientas sin ella.
- **Tiempos:** de 0.8 a 2.5 segundos en una llamada corta. Es una sola prueba por caso: no sirve para comparar velocidad.

### M0 · Cómo contesta hoy `gpt-4o` (31/12/2026)

43 quejas de soporte con la falla provocada (`spec/bench/soporte/soporte_bench.rb`), una vez cada una:

| Aciertos | Inventó | Mostró datos privados | Tiempo por plática | Costo |
|---|---|---|---|---|
| **42 de 43** | 0 | 0 | 3 s la mitad; 7.2 s la más lenta | US$1.19, con el juez y 4 repetidas |

- **La que falló:** `prospeccion_rebote`. Dice que no hay campañas de prospección, en vez de revisar que el correo de esa persona rebotó. Falló las dos veces.
- **Quejas corregidas en el banco** (`casos.rb`), porque Dali ya revisa más que cuando se escribieron: `todo_bien`, `recibido_no_es_enviado`, `telegram_bloqueado` y
  `cuantas_campanas`. La tabla usa sus resultados ya corregidos.
- **Gasto:** M0 tenía US$0.10 y costó US$1.19, porque la medición de `gpt-4o` estaba contada en M1. **El tope total de US$5 no cambia**: quedan US$3.81 para M1 y M2.
- **Para comparar parejo:** los demás modelos usan las mismas 43 quejas y el mismo juez (`gpt-4o`), que también se apaga el 14.
- **Falta en M0 para M2:** guardar cómo contestan hoy los agentes que atienden clientes, antes de cambiarles el modelo.

### M1 · Traductor y modelo de Dali Soporte (31/12/2026)

**Qué se hizo**
- `Kontrolya::OpenaiRequest` (traductor): quien llama arma su petición como siempre; ahí se cambian los nombres, se quita lo que el modelo no admite, se da espacio para
  razonar y se elige la API. La respuesta regresa siempre en el formato de antes. `store: false` en Responses: OpenAI no guarda la plática.
- `AiModels.current`: un modelo apagado se cambia por `gpt-6-luna` desde un día antes de su fecha. Ya cubre a Dali Soporte y a lo que usa `Cases::Ai::BaseService#post`.
- Súper Administrador › Configuración › «Modelo de Dali Soporte» (`SUPPORT_CHAT_MODEL`): lista de 4; de fábrica `gpt-6-luna`. Dali razona poco (`EFFORT = 'low'`) con los nuevos.
- `Kontrolya::AiUsage` conoce los precios nuevos y las respuestas de Responses.

**Medición: 43 quejas** (dos vueltas para los tres que razonan poco)

| Opción | Bien | Tiempo (la mitad) | Costo por plática, con juez |
|---|---|---|---|
| **Luna, razona poco** | **86 de 86** | **1.9 s** | **US$0.002** |
| Terra, razona poco | 86 de 86 | 3.4 s | US$0.004 |
| Sol, razona poco | 84 de 86 (las 2 discutibles) | 3.2 s | US$0.007 |
| Terra, sin razonar | 42 de 43 | 4.0 s | US$0.005 |
| Luna, sin razonar | 41 de 43 (dijo «quedó resuelto» sin comprobarlo) | 2.7 s | US$0.002 |
| `gpt-4o`, hoy | 42 de 43 | 3.0 s | US$0.025 |

**Pláticas difíciles, de varios turnos** (`platica_bench.rb`, solo lo que dice Dali; leídas una por una, sin juez)
- **Luna, 31:** no inventó ninguna causa ni repitió contraseñas. En 7 mandó a investigar a fondo algo que la revisión ya traía o sugería; `gpt-4o`, en su medición anterior, lo hizo en 5,
  casi todas distintas. Eso cuesta unos 2 minutos de espera y cerca de US$0.05.
- **Sol, 5 completas o casi** (otras 6 no corrieron y una quedó cortada por el tope de gasto): igual de correcto y un poco más claro. No alcanza para compararlo a fondo.
- **¿Lo hallado explica la queja?** (`CauseCheck`), 34 comparaciones reales, 3 veces: Luna falló 9 de 102; 6 son de dos casos discutibles. Siempre por estricta: nunca dio por causa algo
  ajeno. Razonar más no la mejora (10 de 102) y Terra falló 9 de 34.

**Recomendado: `gpt-6-luna` razonando poco.** Empata en aciertos, es el más rápido y cuesta unas 10 veces menos que hoy (D3). **Confirmado: queda de fábrica y se cambia en Súper Administrador.**

**Lo que falta o no se midió**
- La medición de `gpt-4o` en pláticas difíciles es de los días anteriores, con versiones previas de Dali: sirve de referencia, no es una comparación pareja.
- Las respuestas a visitantes sin sesión (`chat_answer.rb`) y el resumen de la plática siguen con su modelo: el primero cambia en M2 junto con `AGENTS`; el segundo, en M3.
- Ver la lista nueva en el navegador.
- Al medir dos opciones a la vez se perdieron 14 pláticas; se repitieron de una en una y pasaron. No se confirmó la causa.

**Pruebas:** `openai_request_spec`, `ai_usage_spec`, `app_config_controller_spec`, `support_answer_spec`. Fallan dos que no son de este cambio: la pantalla de Súper Administrador en pruebas (falta
compilar su JavaScript) y `capabilities_spec:39` (módulo `projects`).

**Gasto:** M1 US$1.77. Llevamos US$2.96 de US$5.00; quedan US$2.04 para M2.
