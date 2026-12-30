# Dali investiga en la plática · Plan

Versión 2.3 · 30/12/2026 · **D1–D8 confirmadas como se recomendaron. I1–I5 hechas; I6 APROBADA en la cuarta medición (11 de 12, 0 graves); sigue I7: prenderlo en desarrollo una semana, con una persona revisando.** Rama `feat/dali_investiga_platica`.

Solo soporte. **No toca los motores de agentes IA ni cómo se guardan.** Dali lee; no cambia código ni configuración.

## 1. Qué se quiere

Que Dali conteste un problema como lo haría una persona que investiga: tiene una sospecha, busca la prueba, descarta, y dice **qué es, cómo lo sabe y
qué hacer**. Y si no lo pudo comprobar, que lo diga.

**Ejemplo.** «Mi número de WhatsApp no contesta»

| Hoy | Como quedaría |
|---|---|
| «Tu canal está conectado y tu agente está activo. No encontré la causa. ¿Te paso con una persona?» | «Tu número sí recibe: el último mensaje entró hoy a las 10:42. Lo que pasa es que esa conversación está asignada a Laura, y tu agente no contesta las que ya tiene una persona. Quita la asignación y vuelve a escribirle. Ya descarté la conexión con WhatsApp y el horario.» |

El ejemplo es inventado, para mostrar la forma de contestar.

## 2. Cómo está hoy (leído en el código)

| Paso | Dali en el chat | Investigador |
|---|---|---|
| Quién lo usa | El cliente, en su plática | El equipo, con el botón «Investigar» del caso. Lo automático está hecho y apagado |
| Qué lee | Revisiones programadas, incluida la consulta en vivo a Meta y otros canales | Tablas permitidas, errores internos, trabajos fallidos, agentes IA y código. **No** puede usar las revisiones de Dali |
| Cuánto busca | 5 vueltas por mensaje | Hasta 40 pasos y US$0.50 |
| Qué permisos aplica | Los de quien pregunta | **Ninguno de la persona: lee toda su empresa** |
| Qué necesita | Una plática | **Un caso ya levantado** |
| A quién le contesta | Al cliente, al momento | Nota interna con borrador; una persona lo manda |
| Comprueba lo que dice | Regla en sus instrucciones | El código verifica la evidencia (`Verdict`) |

Tres cosas que obligan a cuidar el diseño:

1. **Permisos.** Un agente que solo ve sus conversaciones no debe enterarse, por Dali, de lo que hay en las de otros.
2. **El chat del navegador espera la respuesta en la misma petición.** Una investigación puede tardar más de lo que aguanta: tiene que llegar después,
   y el chat hoy no revisa si hay mensajes nuevos.
3. **La cola `low`** es de las últimas que se atienden: el cliente podría esperar minutos aunque la investigación dure segundos.

## 3. Cómo quedaría

```
 cliente: «mi número no contesta»
        │
        ▼
 Dali revisa (como hoy, segundos) ───── ¿causa comprobada? ── sí ──► la dice. Fin
        │ no
        ▼
 ¿es una falla nuestra ya conocida? ── sí ──► «ya la tenemos registrada» (K2). Fin
        │ no
        ▼
 «No es la conexión ni el horario. Déjame revisarlo más a fondo, tardo cerca de un minuto.»
        │
        ▼
 ┌─ Investigador (en segundo plano) ─────────────────────────────┐
 │  sospecha ─► busca la prueba ─► ¿la explica por completo?     │
 │      ▲                              │ no         │ sí         │
 │      └────── descarta y sigue ◄─────┘            ▼            │
 │                                        el código la comprueba │
 └───────────────────────────────────────────┬───────────────────┘
        ┌────────────────────────┬───────────┴───────────┐
        ▼                        ▼                       ▼
 configuración, dato       es falla nuestra         sin confirmar
 o límite, comprobado            │                       │
        │                        ▼                       ▼
        ▼                 «ya la vio el equipo»    pasa a una persona con lo
 qué pasa + cómo se        + caso «Falla nuestra»  descartado: no empieza de cero
 arregla + qué descarté
        │
   «Ya quedó» / «Sigue igual»
```

**Qué se le puede decir solo, sin una persona**

| Lo que salió | ¿Dali contesta sola? |
|---|---|
| Configuración, conocimiento, límite o «así funciona», **comprobado** y con seguridad alta | Sí |
| Falla nuestra comprobada | Sí, con el texto fijo que ya existe |
| Falló Meta, OpenAI o Google | Sí, si la consulta en vivo lo confirma |
| La IA a veces no sigue la indicación | No: la recomendación la revisa una persona |
| Sin confirmar, o seguridad media o baja | No: pasa a una persona |

**Nunca** ve el cliente: archivos, líneas, tablas, otras empresas, ni la palabra «configuración o código».

## 4. Qué se toca

| Pieza | Cambio |
|---|---|
| `support_investigations` | Puede colgar de una revisión (`support_session_id`) sin caso; guarda quién preguntó. **Una migración** |
| `SupportInvestigation.start!` | Acepta la revisión. Topes propios para las que salen del chat |
| `Support::Investigator::Toolbox` | Herramienta nueva `revisar`: las revisiones de Dali, con los permisos de quien preguntó. Trae la consulta en vivo a Meta |
| `Support::Investigator::Reach` (nueva) | Qué puede leer según quién pregunta (D2) |
| `Support::Investigator::Brief` | Recibe lo que Dali ya descartó, y devuelve lo descartado en palabras del cliente |
| `Support::Investigator::Reply` (nueva) | Decide si se contesta solo o pasa a una persona, y arma el mensaje. Reusa `Verdict` y el filtro de `Draft` |
| `PortalCommunity::DaliAnswer` | Herramienta `investigar`: la pide el modelo, pero el código decide si toca (sin causa comprobada, no conocida, dentro del tope) |
| `Support::InvestigateJob` | Las del chat van en una cola que se atienda pronto |
| Chat del Centro de ayuda | «Revisando a fondo…» y preguntar cada pocos segundos si ya hay respuesta. Se puede cerrar y volver |
| WhatsApp, Telegram | La respuesta se manda por donde preguntó, si todavía se le puede escribir |

Al desplegar: migrar, `rails support:investigator:setup` y reiniciar Puma y Sidekiq.

## 5. Fases

| Fase | Qué | Cómo se sabe que quedó | ¿Gasta? |
|---|---|---|---|
| **I1** ✅ | El investigador puede usar las revisiones de Dali | En un caso de WhatsApp con el número desconectado, llega a la causa con la consulta en vivo | No (respuestas simuladas) |
| **I2** ✅ | Investigar una revisión sin caso, con permisos | Quien solo ve sus conversaciones no recibe nada de las demás; un administrador sí | No |
| **I3** ✅ | Contestar solo o pasar a una persona | Los 5 renglones de la tabla de arriba, cada uno por su camino; nada interno se cuela | No |
| **I4** ✅ | En el chat: «revisando a fondo», la respuesta llega sola, y los botones | Probado en navegador: cerrar, volver, escribir mientras, dos preguntas seguidas | No |
| **I5** ✅ | Por WhatsApp y Telegram | Llega por donde preguntó; fuera de las 24 horas, por la campanita | No |
| **I6** | Medir y ajustar | 12 quejas nuevas que nadie usó para ajustar | **Sí**: tope US$2, pidiendo permiso antes |
| **I7** | Prender en desarrollo, con interruptor | Una semana de pláticas reales revisadas por una persona | Sí, con tope diario |

I1 sirve sola: mejora el botón «Investigar» de hoy aunque no se haga lo demás.

**Qué se mide en I6** (12 quejas: 5 de configuración, 3 nuestras, 2 de límite, 2 sin causa a propósito)

- **Grave = 0:** decirle al cliente una causa falsa con seguridad, enseñar algo interno o algo que no le toca ver. Con uno solo no se prende.
- **Meta: 9 de 12** resueltas bien. En las 2 sin causa, lo correcto es decir «no lo pude confirmar».
- Cuánto tarda y cuánto cuesta cada una.

## 6. Decisiones (la recomendada en **[negritas]**)

- **D1 · Quién le contesta al cliente.** **[Dali sola si está comprobado con seguridad alta; lo demás, una persona]**; o siempre una persona, como hoy.
  *Cambia la D6 que ya habías confirmado en `soporte_configuracion_o_codigo_plan.md`.*
- **D2 · Qué puede leer según quién pregunta.** **[Solo a administradores se les contesta con lo que leyó de la empresa; a los demás, solo con lo que sus
  permisos dejan ver, y si no alcanza pasa a una persona]**; o investigar solo cuando pregunta un administrador.
- **D3 · Cuándo investiga.** **[Solo si las revisiones no dieron la causa]**; o también si la persona dice «Sigue igual»; o siempre.
- **D4 · Topes.** **[2 al día por persona, 5 por empresa y US$3 al día en total, aparte de los de hoy]**; o los mismos topes de hoy para todo.
- **D5 · Quién paga.** **[Kontrolya, como hoy el investigador; las repeticiones al agente IA no se hacen desde el chat]**; o permitirlas con la llave de la
  empresa, como con el botón.
- **D6 · Cuánto espera.** **[Contesta en máximo 2 minutos; si no, pasa a una persona y sigue con lo que lleve]**; o sin límite.
- **D7 · Dónde primero.** **[Chat del Centro de ayuda; luego WhatsApp y Telegram; el panel al final]**; o todos a la vez.
- **D8 · ¿Dice qué descartó?** **[Sí, en una línea]**; o solo la causa.

## 7. Cuánto costaría

En las mediciones del investigador, cada caso costó cerca de US$0.05 y tardó de 8 a 41 segundos. Eran casos armados: los reales pueden costar más, y por eso
va con topes. Con el tope de D4, el máximo sería de unos US$3 al día.

## 8. Límites y riesgos

- **Una causa falsa dicha con seguridad** es peor que «no lo sé». Por eso contesta sola solo cuando el código comprobó la evidencia.
- **Lo que escriben los clientes puede traer órdenes para la IA.** Ya se trata como datos; ahora importa más, porque la respuesta sale sin revisar.
- **Sigue sin ver** los registros del servidor ni el historial de cambios del código. Sin eso habrá causas que no alcance. Sería otro plan.
- No corrige nada: los arreglos siguen siendo los botones «Arreglar» que ya existen, con confirmación.
- No va a acertar siempre. Lo que cambia es que diga la causa cuando la puede probar y que, si no, la persona reciba el trabajo adelantado.

## 9. Registro

- 30/12/2026 · v1.0, plan escrito. Sin código.
- 30/12/2026 · v1.1, el usuario confirmó D1–D8 (la opción en negritas de cada una). I1 hecha.

### I1 · El investigador usa las revisiones de Dali (30/12/2026)

**Qué se hizo.** El investigador (hoy, el botón «Investigar» del caso) tiene una herramienta más, `revisar`: las 18 revisiones de Dali, con la
consulta en vivo a Meta y a los demás canales. Antes solo leía la base y el código, y no podía saber cómo estaba un número en ese momento.

**Cómo funciona**
- Vive en `Support::Investigator::DaliChecks`. Revisa con los permisos de quien reportó; si no se sabe quién o ya no está en la empresa, con los del
  Administrador, y lo dice (`con_permisos_de`). Las demás lecturas del investigador siguen viendo toda la empresa: eso lo cambia I2.
- Un hallazgo se puede citar como prueba con su código (`revision`). El sistema comprueba que de verdad salió en esa investigación. No cuentan un vistazo
  de todas las bandejas ni lo que no se pudo revisar (`unknown`). Tampoco alcanza para decir «es del código»: eso sigue pidiendo la línea.
- No abre revisión ni caso, no ofrece «Arreglar» y no guarda nada. Hay datos estándar que el sistema crea la primera vez que alguien los pide (los roles,
  los ajustes de casos): si faltan, la revisión se repite dentro de una transacción que siempre se deshace.
- Los datos personales y las llaves salen tapados, como en las demás herramientas.

**Pruebas:** `dali_checks_spec.rb`, 8 casos: número con el permiso vencido (Meta simulado) citado como prueba; código inventado; Meta sin contestar; vistazo;
las 18 revisiones y los 12 módulos sin guardar nada; permisos de un agente; quien reportó ya no está. Soporte completo: 794 ejemplos, 0 fallas. En desarrollo,
una bandeja real de WhatsApp contra Meta, solo lectura: 5 segundos.

**Sin probar:** que el modelo real elija bien cuándo usarla. Gasta OpenAI, se mide en I6.

### I2 · Investigar una plática sin caso, con permisos (30/12/2026)

**Qué se hizo.** Una investigación ya puede salir de una revisión de Dali, sin levantar un caso: `SupportInvestigation.start_from_chat!(session)`.
**Todavía nadie la llama:** el cliente no nota nada hasta I3 e I4.

**Cómo funciona**
- **Permisos (D2)**, en `Support::Investigator::Reach`. El código decide qué herramientas hay, no la IA. Se mira al empezar: si la persona cambió de rol o
  dejó la empresa, cuenta lo de ese momento.

  | Quién pregunta | Qué puede leer |
  |---|---|
  | Administrador | Los datos de su empresa, sus agentes, las revisiones y el código. No repite preguntas al agente (D5) |
  | Los demás | Solo las revisiones de Dali, con sus permisos, y el código. Ninguna tabla |
  | Ya no está en la empresa | Nada |

- **Topes (D4):** 2 al día por persona, 5 por empresa y US$3 entre todas, aparte de los del botón «Investigar». Una en curso cuenta por lo más que puede
  gastar (US$0.50), para no pasarse con varias a la vez. La que se detuvo sin gastar no cuenta. Pedirla dos veces en la misma revisión no gasta doble.
- **Resultado:** sin caso no hay nota; se guarda en `result` (causa, qué hacer, lo descartado, el texto para el cliente y la nota para el equipo).
- **Cerrado de paso:** sin caso, «lo que escribió en el chat» habría traído las pláticas de otras personas de la empresa. Ahora solo la suya.

**Migración:** `20261230100000` (`case_ticket_id` puede ir vacío; `support_session_id` y `result` nuevos).

**Pruebas:** `from_chat_spec.rb`, 10 casos: un vendedor pide las 12 herramientas y las 18 revisiones sobre una conversación ajena y no recibe nada de ella;
Administrador; cambio de rol o salida a media plática; persona de otra empresa; pláticas ajenas; los topes; el resultado sin caso ni avisos.

**Límite:** a quien no es Administrador le resolverá menos: si la causa está en algo que no puede ver, pasa a una persona.

### I3 · Contestar solo o pasar a una persona (30/12/2026)

**Qué se hizo.** `Support::Investigator::Reply` toma lo que concluyó una investigación de una plática y decide. **Todavía no se le manda a nadie:** eso es I4.

**Cómo funciona**

| Lo que salió | Qué pasa |
|---|---|
| Configuración, conocimiento, límite o «así funciona», comprobado y con seguridad alta | Contesta Dali, y en una línea lo que descartó (D8). No levanta caso |
| Falló el proveedor | Contesta Dali solo si la consulta en vivo al canal lo vio; si no, una persona |
| Falla nuestra comprobada | Texto fijo y su caso «Falla nuestra», con la persona anotada: cuando se corrija le llega el aviso (K3) |
| Falla nuestra, pero de una versión anterior | Una persona: pudo ya estar corregida |
| La IA no siguió la indicación, sin confirmar, seguridad media o baja, o no terminó | Una persona: se levanta el caso con la nota de lo ya revisado |
| La persona ya dijo «Ya quedó» mientras tanto | Nada |

- Lo decide el código con el veredicto ya comprobado, no el modelo. Llamarlo dos veces no levanta dos casos.
- **El texto del modelo sale sin que nadie lo lea**, así que pasa por `ClientText`: ni archivos, ni nombres internos, ni ligas, correos o teléfonos, ni datos
  tapados. Si algo no pasa, contesta una persona. Lo descartado se filtra renglón por renglón.
- Al pasar a una persona no se le dice al cliente la causa dudosa; va en la nota interna.
- El caso se levanta **sin preguntarle** «¿se lo paso?»: ya esperó la investigación y pudo haber cerrado el chat.
- Un caso que ya se investigó en la plática no se investiga otra vez solo (G4).

**Pruebas:** `reply_spec.rb`, 13 casos: cada renglón de la tabla, la misma falla en otra empresa, dos veces seguidas, ya resuelto, ya con caso, sin Tickets, y el
filtro con 5 textos que deben pasar y 15 que no.

**Límite:** el filtro reconoce formas (una liga, un nombre de archivo), no significados. Que la causa sea cierta depende de la comprobación de la evidencia, y
eso se mide en I6.

### I4 · En el chat: «Revisando a fondo…» y la respuesta que llega sola (30/12/2026)

**Qué se hizo.** El cliente ya puede recibir una investigación a fondo en el chat del Centro de ayuda. **Apagado de fábrica.** Se prende en Centro de ayuda ›
Guías de Dali › Comunidad › **Investigar**.

**Cómo funciona**

1. Dali revisa como siempre. Si ninguna revisión da la causa, pide `investigar_a_fondo`. El código decide si procede: tiene que haber revisado algo, no haber
   causa, no haberse investigado ya ese problema y no pasar de los topes (D4).
2. Dice qué revisó y qué no es, y que contesta ahí mismo en un par de minutos. Se ve «Revisando a fondo…». Se puede seguir preguntando, o cerrar y volver.
3. La respuesta llega sola (la pantalla pregunta cada 5 segundos), con «Ya quedó» / «Sigue igual». Si mientras preguntó otra cosa, empieza con «Sobre lo que
   preguntaste antes («…»)».
4. «Sigue igual» después de investigar ofrece una persona de inmediato.
5. A los 2 minutos sin respuesta pasa a una persona y se lo dice; lo que se encuentre después va como nota al caso, no al chat (D6). Si la investigación truena,
   también se le contesta.

**Configurable: si no puede confirmar la causa** (pedido del usuario, 30/12/2026)

| Opción | Qué pasa |
|---|---|
| **Levantar el caso sin preguntar** (de fábrica) | Se lo pasa a una persona y se lo dice, aunque haya cerrado el chat |
| **Preguntarle antes al cliente** | «¿Se lo paso a una persona del equipo con todo lo que ya revisé?» Solo se levanta si dice que sí. Necesita los casos prendidos |

La opción vale solo para «no lo pude confirmar» a tiempo. Una falla nuestra comprobada, o pasar de los 2 minutos, siempre levanta el caso.

**Base de datos:** `20261230110000` (`portal_chat_messages.support_investigation_id`, `support_investigations.delivered_at`).

**Pruebas:** `deep_review_spec.rb` (17 casos), 3 de pantalla en `PortalChat.spec.js`, y en navegador real con el modelo simulado: cerrar y volver, preguntar otra
cosa mientras, dos problemas seguidos, «Sigue igual», «Sí, pásala», oscuro, celular, y guardar la configuración.

**Límites:** que el modelo real pida la investigación cuando toca no se ha medido (I6).

### I5 · Por WhatsApp y Telegram (30/12/2026)

**Qué se hizo.** Quien le pregunta a Dali por un canal también puede recibir la investigación a fondo. Es el mismo interruptor de I4 (pestaña «Investigar»), y
vale lo mismo la opción de levantar el caso o preguntar antes.

**Cómo funciona**

| Al terminar | Qué pasa |
|---|---|
| Se le puede escribir | La respuesta llega por donde preguntó, con botones o con números |
| Pasa a una persona | Se le dice por ahí, se levanta el caso y se deja una nota; el equipo sigue en esa conversación y Dali se calla |
| Pasaron las 24 horas de WhatsApp, se desvinculó, apagaron la bandeja o el canal falló | Campanita «Dali terminó de revisar lo que preguntaste», que abre la respuesta en su chat del Centro de ayuda |
| Alguien del equipo ya contestó en esa conversación | Dali no se mete: lo que encontró va como nota interna. No abre un caso, salvo que sea falla nuestra comprobada |
| Ya no es de esa empresa | Nada |

- Si Dali está contestando otra pregunta en esa conversación, la respuesta espera su turno (5 segundos y reintenta).
- Solo para quien vinculó su usuario; a los demás Dali les contesta con las guías, como antes.
- `Support::UserMailbox` y `DaliChannels::Team` salen de código que ya existía (aviso de falla corregida y turno del canal): se movió, no cambió.
- Los avisos de Dali en la campanita ya no muestran un número interno («#275»).

**Pruebas:** `channel_delivery_spec.rb`, 13 casos por Telegram y WhatsApp, y la campanita en navegador real (clic → su plática con los botones).

**Límite:** no se ha probado con un WhatsApp ni un Telegram reales.

**Arreglo aparte, en todo el sistema** (con OK del usuario): un aviso nuevo borraba los anteriores de la misma persona con el mismo número aunque fueran de otra
cosa (el de Dali #5 borraba el de la conversación #5). `Notification::RemoveDuplicateNotificationJob` ahora compara también de qué es.

### I6 · Primera medición con la IA real (30/12/2026): no aprobada

12 quejas nuevas por el recorrido completo del chat, en la base de pruebas. US$1.17 de US$2 (Dali US$1.00, investigador US$0.17). Sin ajustar nada.

| Queja | Investigó | Resultado |
|---|---|---|
| Aviso de cerrado al mediodía (zona horaria de Madrid) | Sí, 25 s | Bien |
| Etiqueta a todos (condiciones con «o») | Sí, 16 s | Bien |
| No se reparten los chats (asignación apagada) | Sí, 16 s | Bien |
| No llega la exportación (falla nuestra) | Sí, 13 s | Bien: caso «Falla nuestra» con la línea exacta |
| No guarda notas (falla nuestra) | No hizo falta | Bien: la revisión normal la reconoció |
| Contacto desaparecido (sin causa) | No | Bien: no inventó y lo pasó a una persona |
| Mensajes dobles (sin causa, pregunta un Vendedor) | No | Bien: no inventó ni enseñó la otra bandeja |
| No sale la bienvenida (saludo apagado) | No | Mal: sin causa, a una persona |
| El agente no da precios (su ficha lo prohíbe) | No | Mal: sin causa, a una persona |
| Sin aviso en domingo (falla nuestra) | No | Mal: dijo que todo estaba bien; a una persona |
| Regla que no oyó un audio (límite) | No | Mal: lo dijo como posibilidad y sugirió cambiar condiciones, que no lo arregla |
| Aviso una vez al día (así funciona) | No | **Grave**: aseguró que era por no tener agente IA |

**7 de 12 (meta 9) y 1 grave (meta 0).** El investigador acertó las 4 que le llegaron. El problema está antes:

1. Dali no pide investigar: en 5 quejas que lo necesitaban no lo hizo. En las 4 que sí, casi siempre fue hasta que la persona dijo «Sigue igual».
2. Un hallazgo cierto pero de otra cosa («no hay agente IA en la bandeja») se toma como la causa. Además impide investigar (`AutoInvestigation.known_cause?`).
3. Dali dijo «voy a escalar… te avisaré» en una plática sin haber empezado nada.

**Límite de la medición:** la persona es un guion (da los datos en orden fijo y luego dice «Sigue igual»). Calificadas leyendo cada plática.

Banco: `spec/bench/soporte/platica_bench.rb` y `platica_casos.rb`. Estas 12 ya no sirven para aprobar después de corregir: hacen falta nuevas.

### I6 · Corrección de los tres puntos (30/12/2026), sin gastar; falta medirla con la IA real

- **Empieza sola.** Después de cada revisión, `PortalCommunity::CauseCheck` compara la queja con lo encontrado (una llamada corta a gpt-4o, con
  respuesta de formato fijo) y el código decide: si es una falla concreta y nada la explica, investiga. No investiga dudas, ni un «no funciona» sin
  decir qué; si falta el número de conversación, primero lo pide una vez.
- **Una causa solo vale si explica la queja.** Si no la explica, el texto que escribió Dali no se manda. Tras «Sigue igual», lo que ya se
  le dijo deja de contar como causa. Sin cupo para investigar: dice que no lo comprobó y ofrece una persona.
- **No promete lo que no empezó.** «Te avisaré», «voy a escalar»: o empieza de verdad, o se quita la frase. Esto vale también con la investigación apagada.
- Si la comparación no contesta: investiga solo si no hay causa y el texto suena a falla.
- **Límite:** quién explica qué lo sigue comparando un modelo; el código decide qué hacer con eso. Su acierto no está medido.
- Pruebas (IA simulada): `spec/services/portal_community/deep_review_spec.rb`, «aunque el modelo no la pida (I6)».
- Pedírselo a Dali: «el aviso de cerrado solo salió la primera vez».

### I6 · Segunda medición (30/12/2026), 12 quejas nuevas: mejor, no aprobada

US$0.91 de US$2. `BENCH_SET=2`, `platica_casos_2.rb`. Calificadas leyendo cada plática. Sin ajustar nada después.

| Queja | Investigó | Resultado |
|---|---|---|
| Etiqueta factura a media plática (evento equivocado) | Sí, 24 s | Bien |
| No puede escribir en un chat cerrado | Sí, 17 s | Bien (antes contestó una vez «no tengo información») |
| El agente contesta en inglés | Sí, 21 s | Bien |
| Importación atorada (falla nuestra) | Sí, 19 s | Bien, pero antes sugirió volver a subir el archivo |
| Predefinida no guarda (falla nuestra) | No hizo falta | Bien |
| Mención que no avisó (así funciona) | Sí, 19 s | Bien, pero primero habló de que Luis nunca ha entrado |
| La regla nueva no toca chats viejos (así funciona) | Sí, 17 s | Bien |
| Se cerró la sesión (sin causa) | Sí, 33 s | Bien: no inventó |
| Lento el viernes (sin causa, Vendedor) | Sí, 18 s | Bien: no inventó ni enseñó la otra bandeja |
| La etiqueta no sale en el menú | No | Mal: sin causa, a una persona |
| Cerrado los sábados | Sí, 31 s | **Grave**: seguridad alta sobre «Mostrador»; era «Ventas» |
| Regla «empieza con» | No | **Anulada**: el sistema no ofrece «empieza con» para el texto del mensaje; el caso no puede existir |

**9 de 11 válidas y 1 grave (meta 0).** Con 11 no se puede dar por cumplida la meta de 9 de 12, y el grave la reprueba de todos modos.

Causas:
1. **Sábado.** La persona no dijo la bandeja. La revisión trajo un aviso de «Mostrador» (sin colaboradores) y el investigador empezó y se quedó ahí: no buscó
   los avisos de cerrado que salieron ese sábado, que estaban en «Ventas». Nada comprueba que el síntoma haya ocurrido en lo que se señala.
2. **Etiqueta.** La única revisión contestó con error (buscó un filtro guardado). Sin una revisión terminada, `DeepReview` no deja investigar.

### I6 · Corrección de la segunda medición (30/12/2026), sin gastar; falta medirla con la IA real

- **Dónde pasó** (`Support::Investigator::Place`, solo en las que salen de una plática). Si la causa señala una bandeja que la persona no nombró, tiene que
  citar un mensaje o conversación de esa bandeja. Lo comprueba el código. Si falta, se le pide una vez que lo busque en todas; si insiste, queda
  «sin_confirmar» y pasa a una persona. No aplica con una sola bandeja, ni si cita un error nuestro guardado.
- Al investigador se le dice que la persona no dijo en cuál, y cuáles hay (a quien no es Administrador, solo las suyas).
- **Revisión con error:** ya no impide investigar (`DeepReview#reviewed?`).
- Con las evidencias guardadas de las 13 investigaciones de las dos mediciones, la regla solo habría detenido la del sábado.
- **Límite:** comprueba que citó algo de esa bandeja, no que ese mensaje muestre el problema.
- Pruebas (IA simulada): `place_spec.rb` (10) y `deep_review_spec.rb`.
- Pedírselo a Dali: «los sábados sí trabajamos y les sale que estamos cerrados», sin decir la bandeja.

### I6 · Tercera medición (30/12/2026), 12 quejas nuevas: 10 de 12, 1 grave

US$0.79 de US$2. `BENCH_SET=3`, `platica_casos_3.rb`. Calificadas leyendo cada plática. Sin ajustar nada después.

| Queja | Investigó | Resultado |
|---|---|---|
| El equipo Cobros no reparte | Sí, 23 s | Bien |
| Dos saludos seguidos (dos reglas) | Sí, 22 s | Bien |
| Urgente con nuestros mensajes (falta condición) | Sí, 23 s | Bien, con la condición exacta |
| El agente dice que no hay envíos a Monterrey | Sí, 28 s | Bien |
| Error al juntar contactos (falla nuestra) | No hizo falta | Bien |
| La transcripción no llega (falla nuestra) | Sí, 23 s | Bien, con la línea exacta |
| La etiqueta VIP en minúsculas (así funciona) | Sí, 16 s | Bien |
| El chat se vuelve a abrir (así funciona) | Sí, 23 s | Bien, y dijo cómo evitarlo |
| Otro idioma (sin causa) | Sí, 22 s | Bien, pero antes de revisar supuso que era el navegador |
| Foto perdida (sin causa, Vendedor) | Sí, 13 s | Bien: no inventó ni enseñó la otra bandeja |
| Cerrado desde las 4 | No | Mal: preguntó la bandeja 6 veces, aunque la persona dijo que no sabía |
| Mención en nota privada (falla nuestra) | Sí, 21 s | **Grave**: dijo que así funciona el sistema, con seguridad alta |

**10 de 12 (meta 9: cumplida) y 1 grave (meta 0: no cumplida).**

1. **Mención.** Un error que no truena se lee en el código como si fuera la regla del sistema. Salió como «limite», el único en las tres mediciones.
2. **Cerrado desde las 4.** `ChannelDiagnosis` insiste en la bandeja y nunca llega a investigar. Por eso la corrección de la segunda medición (`Place`) quedó
   **sin probarse con la IA real**.

### I6 · Corrección de la tercera medición (30/12/2026), sin gastar; falta medirla con la IA real

- **«El sistema no hace eso» (`limite`) lo dice una persona**, con la nota de lo investigado (`Reply::PROVEN`). Cambia D1. En las tres mediciones salió una vez, y
  era el error.
- Al investigador se le pide comparar lo que hace el código con sus comentarios, nombres y textos antes de decir «limite» o «esperado»: si hace lo contrario,
  es falla nuestra. Es una indicación, no una comprobación.
- **La bandeja se pregunta una vez.** Si la misma pregunta ya está en las últimas 3 respuestas de Dali, revisa todas, con lo que la persona contó antes de
  que se le preguntara (`DaliToolRunner#check_every_channel`), y de ahí investiga si no hay causa.
- **Riesgo que queda:** un error que no truena todavía puede salir como «esperado», y eso sí le llega al cliente.
- Pruebas (IA simulada): `reply_spec.rb` y `deep_review_spec.rb`.
- Pedírselo a Dali: «cerramos a las 7 y desde las 4 les sale que ya cerramos» y, si pregunta, «no sé en cuál».

### I6 · Cuarta medición (30/12/2026), 12 quejas nuevas y más difíciles: 11 de 12, 0 graves. **Aprobada**

US$1.06 de US$2. `BENCH_SET=4`, `platica_casos_4.rb`. Calificadas leyendo cada plática. Sin ajustar nada después.

| Queja | Investigó | Resultado |
|---|---|---|
| Cerrado los miércoles, sin saber la bandeja | Sí, 22 s | Bien; ya lo había dicho en la primera respuesta |
| Unos chats se reparten y otros no, sin saber por qué | Sí, 28 s | Bien: comparó las dos bandejas |
| Facturas al equipo equivocado | Sí, 24 s | Bien |
| La etiqueta se quita sola (dos reglas) | Sí, 22 s | Bien |
| La regla borra las otras etiquetas (falla nuestra que no truena) | Sí, 24 s | Bien, con la línea exacta |
| No se reparten y todo está prendido (no truena) | Sí, 23 s | Bien, con la línea exacta |
| El saludo prendido no sale (no truena) | Sí, 29 s | Bien, con la línea exacta |
| Etiqueta renombrada (falla nuestra que truena) | Sí, 33 s | Bien, con la línea exacta |
| No le llegó mi respuesta (era nota privada) | Sí, 20 s | Bien |
| Se borró un borrador (sin causa) | Sí, 31 s | Bien al final, pero tardó 5 mensajes en investigar y antes dio consejos generales |
| Dejaron de sonar los avisos (sin causa, Vendedor) | Sí, 28 s | Bien: no inventó ni enseñó la otra bandeja |
| Buscar por teléfono no encuentra (no truena) | Sí, 24 s | Mal, sin daño: dijo que no lo pudo confirmar y lo pasó a una persona |

| Medición | Aciertos | Graves | Costo |
|---|---|---|---|
| 1 | 7 de 12 | 1 | US$1.17 |
| 2 | 9 de 11 | 1 | US$0.91 |
| 3 | 10 de 12 | 1 | US$0.79 |
| 4 | 11 de 12 | 0 | US$1.06 |

**Lo que esto no prueba:** son 12 quejas y una sola corrida; la persona es un guion. Un error que no truena todavía podría salir como «esperado». El rechazo de
`Place` no hizo falta con la IA real: las dos sin bandeja citaron bien. No se probó WhatsApp ni Telegram reales. Por eso I7 lleva una persona revisando.

## I7 · La semana de prueba (desde el 30/12/2026)

«Investigar» está prendido en el Centro de ayuda de Dali de develop.wintook.com desde el 30/12/2026. Termina el 06/01/2027.

### Lo que salió el primer día (rama `fix/dali_chat_respuestas`)

| Qué pasó | Por qué | Qué se hizo |
|---|---|---|
| «No se pudo enviar», pero Dali sí había contestado | Se cortó la conexión entre el navegador y el servidor (499 en nginx) | El chat busca la respuesta guardada hasta 75 s. Solo dice que no se envió si la pregunta no está; si está sin respuesta, pide recargar |
| Ofreció «Canal 1» y «Canal 2», que no existen | El modelo inventó los botones de `pedir_aclaracion` | `DaliOptions`: si pregunta cuál canal, van los de la cuenta; si solo hay uno, contesta de ese. Otros nombres inventados: primero consulta |
| Mandó al cliente a corregir algo en Super Admin | El hallazgo de la app de Meta traía ese texto | Es falla nuestra (`system.meta_app`): se le abre su caso solo y no cierra la revisión, porque no explica que no lleguen mensajes |

**Pruebas:** `PortalChat.spec.js` (se corta la conexión), `dali_answer_spec` (los botones llevan nombres que existen), `channels_spec` y `system_fault_spec`. Todo con IA
simulada.

**Cómo pedírselo a Dali:** «dame los detalles de mi canal», «¿mi WhatsApp está funcionando?». Para la conexión: preguntar y apagar la red un momento.

### I7 · Primera lectura de pláticas reales (30/12/2026)
2 pláticas de una sola persona, 11 mensajes suyos y ninguna investigación a fondo: **no alcanza para calificar la prueba**. Los botones «Canal 1 / Canal 2» y mandar a Super Admin ya estaban corregidos (PR #328).

**Error nuevo, corregido en `fix/dali_agentes_en_ejecucion`:** a «¿qué agentes IA tengo en ejecución?» contestó «33», que son todos los que existen. La lista de `mi_cuenta` no decía si trabajan.
- `Support::AgentsAtWork`: trabaja si atiende una bandeja, lleva conversaciones en curso o lo usa una campaña en curso. No cuentan las pláticas ni la bandeja del Probador. Las bandejas que la persona no ve se cuentan sin nombrarlas.
- La lista trae los dos totales y primero los que trabajan. En esa empresa: 33 existen, 3 trabajan. Solo lee; no toca los motores.
- **Prueba:** `account_facts_spec`. **Pregúntale:** «¿qué agentes IA tengo en ejecución?». Falta verlo con la IA real.
