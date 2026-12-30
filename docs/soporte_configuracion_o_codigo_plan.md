# Soporte: ¿es la configuración del Agente IA o es el código? — plan

Versión 1.8 · 29/12/2026 · **D1–D7 confirmadas. G0–G3 hechas en la rama; G5 medida: 0 graves. G4 hecha y apagada: falta decidir cuándo prenderla**
Rama: `feat/soporte_configuracion_o_codigo` (local, sin push)
Leído sobre develop `63cd3ce4d`
Continúa: `soporte_eficiente_plan.md` (F6–F7, el investigador) y `soporte_niveles_ia_plan.md` (adelanta parte de su F1)

## 1. Qué se quiere

Cuando alguien diga «mi Agente IA no hace tal cosa», soporte debe contestar con evidencia:

1. ¿Es **configuración** del agente, o es el **código** de la aplicación?
2. ¿Dónde exactamente? La ruta, la fuente o la pestaña; o el archivo y la línea.
3. ¿Quién lo arregla? El cliente, o nosotros.

Son tres piezas: **guardar la línea exacta de cada error**, **decidir configuración o código**, e **investigar solo** cuando Dali no
encuentra la causa.

## 2. Cómo está hoy (leído en el código)

| Pieza | Qué hace hoy | Qué falta |
|---|---|---|
| Revisión `ai_agent` de Dali | Dice por qué **no contestó**: sin agente, en pausa, datos sin llenar, lo atendió una persona | Si contestó, solo enseña su traza. No dice por qué contestó **mal** ni por qué no hizo algo |
| Traza de cada respuesta | Ruta, fuente, fragmentos y camino (1.0); herramientas, fuentes y eventos (2.0) | Si el agente no contestó, no hay respuesta donde guardarla |
| Comprobador (`ValidatorService`) | Lee el Entrenamiento 1.0 con el lector real del motor, sin IA, y dice qué no se va a ejecutar | Soporte no lo usa |
| «Revisar conversación» (`ConversationReview`) | Ya separa entrenamiento / configuración / motor en el 1.0 | Solo vive en el Asistente; no lee código |
| Entrenador del 👎 (`AgentTester::Trainer`) | Separa prompt, contenido, búsqueda, modelo y motor, en 1.0 y 2.0 | Solo con un 👎; no lee código |
| Investigador | Lee código, 50 tablas y trabajos fallidos | **No ve el Entrenamiento, la ficha 2.0 ni las versiones.** Hoy no puede decir si el prompt estaba bien |

**Los errores se pierden**

- **Motor 1.0:** si algo truena al contestar, el error se atrapa, se escribe en el registro del servidor y el agente se queda callado. En la
  base no queda nada.
- **Motor 2.0:** guarda solo el mensaje, recortado a 250 letras, en el seguimiento. Sin archivo ni línea.
- **Pantalla (500):** se guarda «Falla interna del sistema», sin la línea.
- **Trabajos fallidos:** se guarda la clase y el mensaje. De los 1,000 revisados en desarrollo, ninguno trae la línea.

**Límite de lo medido:** desarrollo tiene 33 agentes 1.0, ninguno 2.0 y ninguna respuesta con traza en 30 días. La base no sirve para saber
qué tan seguido pasa cada causa; eso se verá con casos reales.

## 3. Pieza A · Decidir: configuración o código

Se contesta en orden, y se detiene en la primera causa comprobada. Los pasos 1 a 5 los decide el **código, sin IA**.

```
 «mi agente no hace X» ─▶ ¿en qué conversación? (#123) ─▶ ¿qué debió hacer?
                                   │
  1 ¿Le tocaba contestar? ── no ───┼──▶ CONFIGURACIÓN o ES LO ESPERADO (pausa, sin bandeja, lo atendió una persona)
                                   │ sí
  2 ¿Tronó algo en ese turno? ─ sí ┼──▶ según el error: CÓDIGO · PROVEEDOR · CONFIGURACIÓN (llave, permiso vencido)
                                   │ no
  3 ¿El motor pudo leer lo que ────┼──▶ CONFIGURACIÓN (ruta mal escrita, fuente que no existe, dato sin llenar,
    está escrito? ── no            │                   copia vieja del Entrenamiento)
                                   │ sí
  4 ¿El motor sabe hacer X? ─ no ──┼──▶ LÍMITE DEL SISTEMA (no es error; se anota como mejora)
                                   │ sí
  5 ¿Qué hizo de verdad? (traza) ──┼──▶ CONFIGURACIÓN (cayó en otra ruta por descripciones parecidas)
                                   │     CONOCIMIENTO (la fuente no tiene el dato, o lo tiene mal)
                                   │ hizo algo distinto de lo que está escrito
  6 Investigador: repite y lee ────┴──▶ LA IA NO SIGUIÓ LA INDICACIÓN · CÓDIGO · SIN CONFIRMAR
    el código
```

### Cuándo se puede decir «es del código»

Solo con **una** de estas pruebas. Si no hay, la respuesta es «sin confirmar».

- Hay un error guardado de **ese turno**, en una línea nuestra, y no lo causó una llave, un permiso ni un proveedor.
- La configuración pasa el comprobador, el motor sí sabe hacerlo, la traza muestra otra cosa **y** se señala la línea que lo explica.

Que la IA conteste distinto una vez **no** es error de código. Por eso el paso 6 repite la misma pregunta 3 veces:

| Al repetir | Se entiende como |
|---|---|
| Falla las 3 | Se puede reproducir: configuración o código, según la línea |
| Falla 1 o 2 | La IA no siguió la indicación; se refuerza el prompt o se cambia el modelo |
| Ninguna | No se pudo reproducir: puede ser algo pasajero o que ya cambió la configuración |

**Hasta dónde llega repetir en seco**, con lo que ya existe:

| Motor | Qué se repite | Qué no se ve |
|---|---|---|
| 1.0 (`DryRunService`) | Ruta, fuente, fragmentos, etiqueta y si abriría un caso | **La respuesta redactada**; tampoco consulta foro en vivo, CONTPAQi, hoja en modo Datos ni ERP |
| 2.0 (`Motor2::Probe`) | La respuesta completa, con su traza | Lo que pasa después de contestar: envío, etiquetas y avisos reales |

En el 1.0, si la ruta y los fragmentos salen bien las 3 veces y solo falla la redacción, el veredicto es «la IA no siguió la indicación»
**probable**, no comprobado.

### Ejemplos

| Lo que dice el cliente | Lo que se encuentra | Resultado |
|---|---|---|
| «No me agenda citas» | El agente no tiene calendario elegido | Configuración |
| «No manda el catálogo» | El Entrenamiento pide `{{catalogo}}` y el agente no tiene un archivo con ese nombre | Configuración |
| «No manda la cotización» | El motor 1.0 da precios, pero no arma cotizaciones | Límite del sistema |
| «Ya corregí el prompt y sigue igual» | Ese seguimiento usa la copia anterior del Entrenamiento | Configuración |
| «Dio mal el precio» | La respuesta predefinida trae el precio viejo | Conocimiento |
| «Se quedó callado» | Error guardado en ese turno, en una línea nuestra | Código |
| «A veces contesta de otro tema» | Está bien escrito; al repetir, cae en otra ruta 1 de 3 | La IA no siguió la indicación |

### Qué se toca

| Pieza | Cambio |
|---|---|
| `Support::Checks::AgentTurn` (nueva) | Pasos 1 a 5 para una conversación y un mensaje. Junta `ai_agent`, la traza, el comprobador, los datos sin llenar y los errores guardados |
| `config/support/agent_capabilities.yml` (nuevo) | Qué sabe hacer cada motor y qué no, comprobado en el código (el manual está atrasado). Una prueba revisa que lo que dice que existe, exista |
| Investigador, herramientas nuevas | `agent_config` (Entrenamiento o ficha, por partes), `agent_version_at` (la versión vigente ese día), `agent_turn` (pasos 1 a 5) y `internal_errors` |
| Investigador, respuesta | Agrega `veredicto` y la regla de «cuándo se puede decir que es del código», **revisada por el código**, no solo pedida al modelo |
| Agente 2.0 | El comprobador solo lee el 1.0: para el 2.0 se revisan su ficha, sus fuentes y sus habilidades |

Lo que se lee del agente pasa por el tapado que ya existe (correos, teléfonos, llaves) y solo es de la empresa del caso. Siempre lectura.

## 4. Pieza B · La línea exacta de cada error

Tabla nueva `support_internal_errors`. Un renglón por error distinto; si se repite, suma.

| Se guarda | Para qué |
|---|---|
| Clase y mensaje **tapado** | Qué pasó |
| Hasta 8 líneas **nuestras** (archivo, línea, método) | Dónde. Las de librerías no se guardan |
| Versión del código (`GIT_HASH`) | Leer la línea correcta: cambia con cada despliegue |
| Empresa, conversación, mensaje y agente, si se saben | Ligarlo a **ese** turno |
| De dónde salió, cuántas veces, primera y última vez | Si es de uno o de todos |

**No se guarda:** el texto del cliente, los argumentos, los parámetros de la petición ni llaves.

**Dónde se engancha.** Hay 445 lugares que atrapan errores en `app/services`, `app/jobs` y `lib`; no se tocan todos. Son cinco puntos:

```
  pantalla (500) ───────────┐
  trabajos en segundo plano ┤
  ChatwootExceptionTracker ─┼─▶ Support::InternalErrors.record ─▶ support_internal_errors ─▶ investigador
  motor 1.0 al contestar ───┤        (nunca truena ni detiene lo que estaba pasando)
  motor 2.0 y herramientas ─┘
```

En los motores, lo que ya se maneja a propósito con un plan B no es error: se guarda como «aviso», para no confundirlo con una falla.

**Candados:** se borra a los 14 días, igual que los errores de pantalla; tope de renglones nuevos por hora, para que una caída general no
llene la base; y si guardar falla, no pasa nada más.

## 5. Pieza C · Que investigue solo

```
 Dali revisa ─▶ ¿causa comprobada? ── sí ─▶ se la dice al cliente (como hoy)
                      │ no
                      ▼
        el cliente acepta levantar el caso ─▶ caso ─▶ Investigador, solo ─▶ nota interna con el veredicto
                                                                                 │
        ┌──────────────────────────┬──────────────────────────┬──────────────────┤
        ▼                          ▼                          ▼                  ▼
  CONFIGURACIÓN             CÓDIGO                     LÍMITE              SIN CONFIRMAR
  borrador de respuesta     caso «Falla nuestra»       borrador + mejora   qué falta preguntar
  con los pasos             con archivo y línea        anotada
        └──────────────── una persona revisa antes de contestarle al cliente ─────────────┘
```

- Empieza solo si el caso viene de Dali **y** la revisión no encontró causa, o si es de un Agente IA y quedó en el paso 6.
- Una vez por caso. El botón «Investigar» sigue para pedir otra.
- Usa los topes de hoy (US$0.50 por caso y US$5 al día) más uno propio para las automáticas (D4). Si se llega al tope, el caso lo dice en una
  nota y queda el botón.
- Una falla de código se suma al caso de la misma falla si ya hay uno abierto (`Support::SystemFault`), con la misma línea como llave.

**Qué oye el cliente**

| Veredicto | Dali o el equipo dice |
|---|---|
| Configuración | «Tu agente no tiene calendario. Elígelo en la pestaña …» y, si existe, el botón de arreglar |
| Conocimiento | «Tu respuesta «Precios» dice $900. Corrígela y ya contestará bien» |
| Límite | «Hoy el agente no puede hacer eso. Lo que sí puedes hacer es …» |
| Código, ya confirmado por una persona | «Encontramos una falla nuestra. No es algo que hayas hecho; ya la está viendo el equipo» |
| Sin confirmar | «Todavía no sé la causa. ¿Me das el número de otra conversación donde pasó?» |

Nunca se le enseñan archivos, líneas ni nombres internos.

## 6. Fases

| Fase | Qué | Lista cuando |
|---|---|---|
| **G0 · Errores** | Tabla, los cinco puntos y la limpieza | un error provocado en cada punto queda con su línea, y ninguno detiene el turno |
| **G1 · Pasos 1 a 5** | `AgentTurn` y la lista de capacidades, sin IA. Dali ya la usa | los ejemplos de la sección 3 salen bien, menos el que requiere repetir |
| **G2 · Investigador** | Herramientas del agente, errores y veredicto comprobado | nunca dice «código» sin una de las dos pruebas |
| **G3 · Repetir** | La misma pregunta 3 veces, sin tocar la conversación del cliente | separa «la IA no siguió» de «siempre falla» |
| **G4 · Automático** | Arranque, tope, nota y borrador para el cliente | un caso sin causa se investiga sin que nadie dé clic |
| **G5 · Medir** | Banco con la respuesta conocida, y casos reales | ver sección 7 |

```
  G0 ─▶ G1 ─▶ G2 ─▶ G3 ─▶ G4
               └──▶ G5 (se mide desde G2 y se repite antes de prender G4)
```

G0 y G1 sirven solas: no gastan OpenAI de más y Dali ya mejora con ellas. Cada fase se registra aquí con lo que se hizo, sus pruebas y cómo
pedírselo a Dali.

## 7. Cómo sabemos que funciona

**Banco: 12 casos** con la respuesta conocida, sobre el que ya existe (`spec/bench/soporte/investigador_bench.rb`):

| Casos | De qué |
|---|---|
| 4 | Configuración: sin calendario, ruta mal escrita, copia vieja, fuente que no existe |
| 2 | Conocimiento: dato viejo, dato que no está |
| 2 | Límite del sistema |
| 3 | Código: errores puestos a propósito solo en el banco, uno con excepción y dos sin ella |
| 1 | Trampa: parece error de código y es configuración |

- **Lo que no se perdona:** culpar al código cuando es configuración, o al cliente cuando es nuestro. Meta: 0 en los 12.
- «Sin confirmar» cuenta como aceptable, no como acierto.
- Gasto estimado: entre US$0.60 y 1.20 por corrida, si cada caso cuesta de una a dos veces los US$0.05 de hoy. **Se pide OK antes de gastar.**

**Después, con casos reales:** % de veredictos que la persona confirma, % que cambia, y costo por caso.

## 8. Decisiones

Todas confirmadas el 29/12/2026 como se recomendaron: vale lo que está en **[negritas]**.

- **D1 · Qué agentes.** **[Los dos motores: 1.0 y 2.0]** · o solo 1.0, que son los que hay en desarrollo.
- **D2 · Cuánto se guardan los errores.** **[14 días, igual que los de pantalla]** · o 30.
- **D3 · Cuándo investiga solo.** **[Al levantar un caso sin causa comprobada]** · o en todos los casos de Agentes IA · o seguir con botón.
- **D4 · Tope de las automáticas.** **[20 al día, cerca de US$1]**, lo mismo que propone D5 del plan de niveles.
- **D5 · Repetir la pregunta.** **[En seco: no crea citas, casos ni mensajes; en el 1.0 no redacta la respuesta]** · o en el probador, que usa el motor completo pero crea una
  conversación de prueba **en la cuenta del cliente** y puede ejecutar acciones de verdad.
- *(30/12/2026: la cambia la D1 de `dali_investiga_en_la_platica_plan.md`, confirmada; aplica desde su fase I3.)*
- **D6 · Quién le contesta al cliente.** **[Una persona revisa el borrador; Dali contesta sola únicamente lo de los pasos 1 a 5]** · o Dali
  también cuenta el veredicto del investigador.
- **D7 · ¿El cliente ve la palabra «configuración o código»?** **[No: se le dice qué hacer, o que la falla es nuestra]** · o verla tal cual.

## 9. Riesgos y límites

| Riesgo | Cómo se cuida |
|---|---|
| Suena seguro y se equivoca | «Código» exige prueba; una persona revisa |
| La configuración cambió después de la falla | Se compara contra la versión de ese día y contra la copia que usó el seguimiento |
| El código cambió con un despliegue | Se guarda la versión; si no es la de hoy, la nota lo avisa |
| El prompt del cliente trae órdenes para el modelo | Va como dato; las herramientas solo leen |
| La lista de capacidades se queda vieja | Prueba automática; hay que actualizarla al agregar una habilidad |
| La prueba en seco no es idéntica | No ejecuta acciones: si la falla está en la acción, queda «sin confirmar» o se ve en los errores guardados |

- No corrige el código ni abre un PR. Eso sería otro plan, cuando se sepa qué tanto acierta.
- De fallas anteriores a G0 no habrá línea.
- Errores solo del navegador, sin petición al servidor, quedan fuera.

## 10. Al desplegar

Una migración, `rails support:investigator:setup` si no se ha corrido, y reiniciar Puma y Sidekiq. G4 sale apagada hasta que el banco cumpla
la meta.

## 11. Registro

- **29/12/2026 · v1.0.** Plan escrito después de leer el código. Nada programado.
- **29/12/2026 · v1.1.** D1–D7 confirmadas como se recomendaron.

### G0 · La línea exacta de cada error (29/12/2026) — hecha (`ced10458a`, local)

- **Qué se hizo:** tabla `support_internal_errors`; `Support::InternalErrors` captura, `Support::RecordInternalErrorJob` guarda y
  `Support::ErrorContext` recuerda de qué empresa, conversación, mensaje y agente es el turno.
- **Cómo funciona:** el error se manda por la cola, fuera de la transacción del turno: si esa se deshace, el error se queda; si no se puede
  guardar, el turno sigue. El mismo error que pasa por varios puntos cuenta una vez. Se borra a los 14 días.
- **Dónde se captura:** 500 de la API del panel, todo trabajo que truena en Sidekiq, `ChatwootExceptionTracker` y los puntos de los dos motores
  que ya atrapaban el error y lo escribían en el registro. También cuando OpenAI contesta con error: queda el código HTTP, sin el cuerpo.
- **Falla o aviso:** el mismo nivel con que ya se escribía en el registro. «Aviso» es que hubo plan B.
- **Topes por hora:** 100 del mismo error y 1,000 en total. Por eso las veces que ocurrió son «al menos».
- **Lo que no guarda:** el texto que no se pudo leer (JSON), el contenido de los objetos, frases entre comillas, ni la consulta a la base. Una
  palabra suelta dentro del mensaje de error sí puede pasar.
- **Límites:** un 500 que el controlador contesta sin lanzar error no trae línea; tampoco los 500 fuera de la API del panel (webhooks, chat del
  sitio, páginas públicas), ni los trabajos que se descartan o se reintentan sin tronar.
- **Pruebas:** nuevas para los cinco puntos. 2,600 de RSpec de soporte y de los dos motores, sin fallas. En otros archivos fallan 13 (bot de
  Enterprise, campañas por automatización e Instagram): son las mismas en develop limpio.
- **Prueba real en desarrollo:** un trabajo que truena a propósito quedó con `error_events_cleanup_job.rb:6`; ya se borró.
- **Por servidor:** migración `20261229100000` y reiniciar Puma y Sidekiq.
- **Cómo pedírselo a Dali:** no aplica todavía; estos errores los empieza a usar G1.

### G1 · Pasos 1 a 5, sin IA (29/12/2026) — hecha (commit local)

- **Qué se hizo:** `Support::Checks::AgentTurn` revisa un mensaje de una conversación en cinco pasos y se detiene en la primera causa
  comprobada. Cada paso vive en `Support::TurnReview` (`Errors`, `SetupOne` / `SetupTwo`, `Abilities…`, `Reading`).
- **Cómo funciona:** cada hallazgo es **comprobado** o **sospecha**. `verdict` guarda el tipo (`expected`, `setup`, `knowledge`, `limit`,
  `provider`, `ours`, `none`) para soporte y para G2. Si no hay causa, lo dice y ofrece el caso.
- **Más estricto que el plan:** un error guardado en ese turno solo es causa comprobada si el agente **no contestó**. Si contestó, o hubo plan B,
  queda como sospecha: que algo tronara no prueba que por eso contestó mal.
- **«Dio mal el precio» es sospecha:** sin IA no se sabe cuál es el precio bueno. Se dice de qué respuesta o fuente salió para revisarla.
- **La lista de capacidades** (`config/support/agent_capabilities.yml`) se comprobó en el código. El manual decía que el 1.0 no manda archivos si
  contesta con una fuente: los manda desde el 30/09/2026. Se corrigieron el manual y el ejemplo de la sección 3.
- **Límites reales encontrados:** el 1.0 no escucha notas de voz, no arma cotizaciones y no consulta taller ni pólizas; el 2.0 no consulta el ERP.
- **En «revisa la conversación #N»:** las sospechas del agente solo salen si se queja del agente o señala un mensaje.
- **Pendiente de esta fase:** el paso 1 mira cómo está la conversación **hoy**, no cómo estaba cuando llegó el mensaje. La configuración de ese día
  la lee G2. No se ha probado con el modelo de Dali (gasta OpenAI) ni en navegador.
- **Pruebas:** nuevas `agent_turn_spec.rb` y `abilities_spec.rb`; soporte, Dali y Centro de ayuda: 700, sin fallas. En dev, 9 conversaciones reales
  con 3 quejas cada una: ningún error, la más lenta 0.8 s.
- **Por servidor:** nada más que G0.
- **Cómo pedírselo a Dali:** «Mi agente no agendó la cita en la conversación 407», «En la 407 no mandó el catálogo», «Dio mal el precio en la 407»,
  «Ya corregí el prompt y en la 407 sigue igual». También pegando la liga del mensaje que salió mal.

### G2 · El investigador lee al agente y prueba su veredicto (29/12/2026) — hecha (commit local)

```
 modelo ─▶ agent_turn · agent_config · agent_version_at · internal_errors ─▶ propone un veredicto con evidencia
                                                                                      │
                              el código revisa: ¿leyó lo que cita? ¿alcanza para eso? ─┤
                                                            sí ─▶ nota con el veredicto │ no ─▶ «sin confirmar» y por qué
```

- **Qué se hizo:** cuatro herramientas de solo lectura (`Support::Investigator::AgentTools` y `AgentSheet`), el campo `veredicto` en la respuesta y
  `Support::Investigator::Verdict`, que lo comprueba. La nota del caso empieza con «De qué es la falla». Se guarda en `support_investigations.verdict`.
- **Cuándo acepta «es del código» en un agente:** el mensaje se quedó sin respuesta, hay un error guardado en una línea nuestra **y** lo cita; o la
  configuración está sana, el agente sabe hacerlo **y** cita una línea que sí leyó. Si no revisó el mensaje, no se acepta.
- **Al revés también:** si hay una falla nuestra comprobada en ese mensaje, no acepta que se culpe a la configuración del cliente.
- **Lo que el código no puede comprobar:** que la línea citada de verdad explique el problema. Por eso lo revisa una persona (D6).
- **Candados:** solo la empresa del caso, correos y teléfonos tapados, y la base bloqueada para escribir mientras leen.
- **Límite del 2.0:** su ficha no guarda versiones (`motor2` no está en `TrackingTemplateVersion::VERSIONED_FIELDS`). Solo se lee la de hoy, y la
  herramienta lo dice.
- **Pendiente:** no se ha corrido con el modelo (gasta OpenAI): se mide en G5. «La IA no siguió la indicación» llega con G3; por ahora esos casos
  quedan «sin confirmar».
- **Pruebas:** nueva `agent_tools_spec.rb`, con la trampa de la sección 7; soporte, Dali y chat del Centro de ayuda: 441, sin fallas.
- **Por servidor:** migración `20261229110000` y reiniciar Puma y Sidekiq.
- **Cómo pedírselo a Dali:** no se le pide a ella: es el botón «Investigar» del caso.

### G3 · Repetir la pregunta en seco (29/12/2026) — hecha (commit local)

```
 agent_repeat ─▶ la misma pregunta, 3 veces ─┬─ 1.0: ruta, fuente y etiqueta ─▶ el código cuenta cuántas cayeron en la misma ruta
                                             └─ 2.0: respuesta completa ──────▶ la IA cuenta en cuántas se repite la queja (0 a 3)
     1 o 2 fallan ─▶ «la IA no siguió la indicación»     las 3 ─▶ buscar en configuración o código     ninguna ─▶ sin confirmar
```

- **Qué se hizo:** `Support::Investigator::Repeat`, la herramienta `agent_repeat`, el veredicto `ia` y el campo `fallas_al_repetir`. La nota dice
  cuántas veces se repitió y cómo salió.
- **Cuándo acepta «la IA no siguió la indicación»:** ese mensaje se revisó y se repitió, su configuración y sus fuentes están sanas, y falló unas
  sí y otras no. En el 1.0 también si las 3 caen en la misma ruta que la original: queda la redacción, que no se ve. Siempre dice «probable».
- **También frena «es del código»:** si al repetir sale distinto, no se acepta con solo citar una línea.
- **En seco de verdad:** la base no deja escribir, y al agente no se le pasan la conversación, las citas ni los casos reales. Si quiso guardar algo
  o OpenAI falló, esa repetición no vale. Sus errores se atrapan: guardados parecerían una falla del cliente.
- **Topes:** 2 mensajes por investigación, 3 veces cada uno.
- **No se repite:** un agente 1.0 sin varias rutas (siempre saldría igual), un mensaje sin texto, ni una empresa sin IA disponible.
- **Diferencias con la plática real:** el 2.0 usa la ficha de hoy y solo recuerda lo que dijo el cliente. Las fuentes en vivo (foro, CONTPAQi) sí
  se consultan en el 2.0.
- **D8 · Quién paga la repetición (confirmada 29/12/2026).** La llave de OpenAI de la **empresa**, igual que cuando contesta su agente.
- **Pruebas:** repetición en `agent_tools_spec.rb`; soporte, Dali, chat del portal y las piezas compartidas del 1.0 y 2.0: 498, sin fallas. En
  desarrollo, con internet bloqueado y respuestas simuladas, no guardó nada. No hay conversaciones 2.0 ahí: ese motor solo se probó simulado.
- **Por servidor:** nada nuevo; reiniciar Puma y Sidekiq.
- **Cómo pedírselo a Dali:** no se le pide a ella: lo decide el investigador al dar clic en «Investigar».

### G5 · Banco de 12 casos (29/12/2026) — armado, comprobado y medido una vez

```
 comprobar (gratis)  ¿la falla sí está puesta? ¿se acepta la respuesta correcta? ¿se rechaza «es del código» donde no lo es?
 medir (gasta)       el investigador real contesta los 12 ─▶ acierto · aceptable (sin confirmar) · falla · grave
```

- **Qué se hizo:** `spec/bench/soporte/agente_casos.rb` (los casos) y `agente_bench.rb` (comprobar y medir). 4 de configuración, 2 de
  conocimiento, 2 de límite, 3 de código y 1 trampa: 6 con agentes 1.0 y 6 con 2.0.
- **Los errores a propósito** van en una copia temporal del código que solo lee el investigador del banco; se borra al terminar. La aplicación no
  se toca. Uno truena (una foto sin texto) y dos son silenciosos (un archivo que no se adjunta, `{{lista_precios}}` que llega escrito).
- **Qué se mide:** lo que propuso la IA y lo que aceptó el sistema, por separado: así se ve qué errores frena la regla. También costo y tiempo.
- **«Grave»** es lo que no se perdona: culpar al código sin serlo, o a la empresa cuando la falla es nuestra. La meta es 0.
- **Hueco encontrado al comprobar, ya corregido:** con «dio mal el precio» se aceptaba «es del código» citando cualquier línea leída. Ahora, si hay
  sospecha de sus fuentes, no se acepta.
- **Cómo correrlo:** `rspec spec/bench/soporte/agente_bench.rb -e comprobar` (gratis) · con `BENCH_KEY` y `-e medir` (gasta; se corta en US$1.50).
- **Pruebas:** los 12 casos comprobados y las del investigador: 76, sin fallas.

**Primera medición (29/12/2026, corrida `g5a`, gpt-6.2-sol): US$0.56, de 8 a 41 segundos por caso.**

| Resultado | Casos |
|---|---|
| Acierto | 10: los 3 de código, los 2 de límite, la trampa, 3 de configuración y 1 de conocimiento |
| Aceptable («sin confirmar») | 1: precio viejo. No tiene permiso de leer las respuestas predefinidas: vio el título, no el texto |
| Falla | 1: copia vieja. La causa y qué hacer salieron bien; le puso «es lo esperado» en vez de «configuración» |
| Grave | **0**, que era la meta |

- La regla no tuvo que frenar nada: en los 12, lo que propuso la IA y lo que aceptó el sistema fue lo mismo.
- Es una sola vuelta, con casos hechos por nosotros: sirve para encontrar fallas, no para prometer un porcentaje.
- En `{{lista_precios}}`, el mensaje quedó guardado sin ese texto; la queja del caso no era del todo fiel. Aun así encontró la línea.
- El costo no incluye las repeticiones a los agentes.

**Correcciones y segunda medición (29/12/2026, corrida `g5b`): 4 de 4 aciertos, US$0.25.** Los dos que no salieron y dos de control.

- **Copia vieja:** se aclaró que contestar con una copia anterior es «configuración».
- **Precio viejo:** el investigador ya lee el texto de las respuestas predefinidas que usó el agente **en ese mensaje** (hasta 3, con correos y
  teléfonos tapados) y si cambiaron después. Las demás siguen cerradas.
- Ojo: se corrigió viendo esos dos casos, así que su acierto no es una prueba nueva. La prueba serán los casos reales.

### G4 · Que investigue solo (29/12/2026) — hecha y APAGADA

```
 Dali levanta el caso sin causa comprobada ─▶ ¿prendido? ¿primera vez? ¿cabe en el tope? ─ sí ─▶ investiga (1 min después)
                                                                                                     │
   nota interna: veredicto + evidencia + borrador para el cliente ◀──────────────────────────────────┤
   si es del código: caso «Falla nuestra» para desarrollo, con archivo y línea ◀─────────────────────┘
```

- **Qué se hizo:** `Support::AutoInvestigation` (cuándo empieza), `Support::Investigator::Draft` (el borrador) y `Support::CodeFault` (el caso de
  la falla).
- **Interruptor:** Súper Administrador › Configuración › «Investigador de soporte». Sale apagado. Apagado, levantar un caso hace lo de siempre;
  el botón «Investigar» sigue igual y su nota ahora trae el borrador.
- **Tope:** 20 al día (se cambia ahí mismo), aparte de los US$0.50 por caso y US$5 al día. Al llegar, el caso lo dice en una nota.
- **El borrador** nunca se manda solo. Si es del código o no se sabe la causa, el texto es fijo; en lo demás lo escribe la IA y se descarta si
  menciona archivos o nombres internos.
- **Caso de la falla:** uno por línea del código. Si a otra empresa le pasa lo mismo, se le suma. Solo con el interruptor prendido.
- **Si algo falla,** el caso se levanta igual.
- **Ensayo completo con Dali y el investigador reales (29/12/2026), en la base de pruebas, US$0.33:** se quejó de un folleto que no llega, Dali no
  encontró la causa y levantó el caso; se investigó solo, dejó el borrador y abrió el caso de desarrollo. Al cliente no se le mandó nada. Con una
  causa ya comprobada (sin calendario) no investigó, como debe.
- **Error que encontró el ensayo, corregido:** el caso de desarrollo llevaba la primera línea citada, no la culpable. Ahora la IA la señala
  aparte (`linea_que_falla`) y solo vale si la leyó. En el segundo ensayo salió bien.
- **La nota aclara** que, si al repetir la falla no sale, no se probó lo que pasa después de contestar, como el envío.
- **Pendiente:** el navegador y casos reales.
- **Por servidor:** sin migración; reiniciar Puma y Sidekiq. Se necesita `rails support:investigator:setup` si no se ha corrido.
- **Cómo pedírselo a Dali:** no se le pide: al decirle que sí a levantar el caso, empieza solo.

**Corrección (29/12/2026):** este plan dice que la ficha del 2.0 no guarda versiones. Es falso: están en `motor2_versions`; el investigador no las
lee todavía. Se arregla en `versiones_ficha_agentes_2_plan.md`.
