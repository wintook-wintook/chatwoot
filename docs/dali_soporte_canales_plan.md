# Dali Soporte por WhatsApp, Telegram y otros canales — plan (F9)

Versión 1.0 · 28/12/2026 · D16–D24 confirmadas (28/12/2026) · **C0–C4 hechas**
Rama: `feat/dali_soporte_canales` (sale de `feat/soporte_mas_modulos`)
Continúa: `soporte_eficiente_plan.md`

## 1. Qué se quiere

Que el agente que contesta en el Centro de ayuda conteste también por la bandeja que se active, con las mismas revisiones y los mismos permisos.

```
                         mensaje a una bandeja con Dali Soporte
                                        │
                        ¿lo tiene una persona del equipo? ── sí ─▶ Dali no contesta
                                        │ no
                        ¿viene de un grupo? ── sí ─▶ Dali no contesta
                                        │ no
                        ¿trae un código para vincular? ── sí ─▶ vincula y saluda
                                        │ no
                              ¿está vinculado?
                         no │                      │ sí
                            ▼                      ▼
                  solo guías (ChatAnswer)    su usuario · su empresa · sus permisos
                  + cómo vincularse          (DaliAnswer, lo mismo que en el Centro de ayuda)
                            │                      │
                            └──────────┬───────────┘
                                       ▼
                    respuesta por el mismo canal, con botones donde se pueda
```

## 2. Lo que ya existe (leído en el código)

| Pieza | Hoy | Sirve |
|---|---|---|
| Quien piensa | `PortalCommunity::DaliAnswer`: recibe portal, plática y usuario | tal cual |
| Solo guías | `PortalCommunity::ChatAnswer` | tal cual, para quien no está vinculado |
| La plática | `PortalChat` + `PortalChatMessage`; «Pláticas», reporte e historial salen de ahí | falta ligarla a la conversación |
| Guardar y contestar | `PortalCommunity::ChatReply` (salió de `ChatsController` en C0) | tal cual |
| Botones | mensajes `input_select`: WhatsApp, Telegram y Messenger ya los pintan | sí; en los demás, lista numerada |
| Un solo agente a la vez | `Message#analyze_for_active_trackings` decide el orden | Dali Soporte entra ahí |
| Varios mensajes seguidos | `Motor2::ReplyJob` espera y contesta solo el último | mismo patrón, juntando los que mandó |
| Una persona ya contestó | `Motor2::InboxRouter.for_people?` | misma regla |
| Hablar con una persona | `PortalCommunity::HumanHandoff` levanta el caso | además debe callar a Dali en esa conversación |
| Grupos | Telegram los ignora; **un grupo de WhatsApp sí entra**, como un solo contacto | hay que excluirlos |

## 3. Quién escribe (lo delicado)

Dali enseña datos de una empresa. Un teléfono parecido o un nombre no bastan: hace falta una prueba.

```
  Centro de ayuda (con sesión)                       WhatsApp / Telegram
  «Usar Dali en WhatsApp»
        │ crea un código: 8 caracteres, 10 minutos, un solo uso
        ▼
  «Manda este código a…»  ─────── la persona lo manda ──────▶  código válido
        ▲                                                         │
        └──── «Se vinculó tu WhatsApp ····1234» ◀──────────────────┘
              [ Desvincular ]
```

- El código lo saca quien ya entró con su sesión. **No sirve pedirlo por el canal.**
- Se guarda en Redis solo su huella. Tras 5 códigos malos, ese contacto espera 1 hora.
- La vinculación se guarda en el **contacto de ese canal** (`contact_inbox`), no en el contacto: si dos contactos se unen, uno no hereda el acceso del otro.
- En cada mensaje se vuelve a revisar que el usuario siga existiendo y en qué empresas está: si lo quitan de una, deja de verla al momento.
- Un aviso junto al código: «No lo compartas: quien lo mande podrá ver tu cuenta».
- Límite que queda: quien tenga ese teléfono desbloqueado ve lo que Dali contesta. Por eso caduca (D20) y se puede desvincular.

### Datos nuevos

| Dónde | Qué |
|---|---|
| `support_channel_links` (nueva) | contact_inbox (único mientras esté vigente), usuario, vinculado el, último uso, desvinculado el |
| `portal_chats.conversation_id` | la plática que sale de una conversación; vacía en el Centro de ayuda |
| `support_channel_inboxes` (nueva) | bandeja, activa o no, quién la cambió y cuándo |

Una plática por conversación y persona. Si se vincula a media conversación, empieza una plática nueva: lo de antes no se mezcla.

## 4. Cómo se ve en el canal

| En el Centro de ayuda | En el canal |
|---|---|
| Botones de opciones | WhatsApp: hasta 3 botones; con más, lista. Telegram y Messenger: botones. Los demás: «1) … 2) …», y se acepta el número |
| Selector de empresa | Dali pregunta la empresa, o se escribe «cambiar de empresa» |
| 👍 / 👎 | no hay; quedan «Ya quedó» y «Sigue igual» |
| Tarjeta «Arreglar» | no sale (D19): explica qué hacer y manda la liga para confirmarlo en el sistema |
| Ligas con formato | se convierten a texto con su dirección |
| Tarjeta del test del canal | texto con el resultado; la prueba no se puede correr sobre la misma bandeja por la que se platica |
| «escribiendo…» | no se promete; si pasa de 20 s, manda «Lo estoy revisando» |

- Los títulos largos no caben en un botón de WhatsApp: en ese caso va lista numerada, para no cortar el nombre de una empresa.
- Fotos y audios: al principio contesta «cuéntamelo por escrito».
- Siempre contesta a un mensaje recién llegado, así que cae dentro de las 24 horas de WhatsApp. Un aviso que llegue después (terminó una prueba) no se manda si ya pasaron.

## 5. Activarlo y desactivarlo

**En la configuración del canal** (pedido 28/12/2026): Configuración › Bandejas de entrada › la bandeja › pestaña nueva «Dali Soporte».

```
  Ajustes │ Agentes │ Horario de atención │ Configuración │ Dali Soporte
  ┌────────────────────────────────────────────────────────────────┐
  │  Dali Soporte contesta en esta bandeja            [ ●── ] Activo │
  │  Contesta a quien escriba. A quien vinculó su usuario le revisa   │
  │  su cuenta; a los demás les contesta solo con las guías.         │
  │                                                                │
  │  Vinculados: 12 [ Ver ]                Preguntas hoy: 34         │
  └────────────────────────────────────────────────────────────────┘

  Si no se puede:  ⚠ La atiende el agente IA «Vendedor». Quítalo de esta bandeja para activar Dali Soporte.
```

- La pestaña solo sale en bandejas de la cuenta de Kontrolya (D18), a administradores, y no en «Interno».
- **Al desactivar:** deja de contestar al momento, también lo que estaba esperando turno. Los mensajes siguen llegando para el equipo.
  No se borra nada: las vinculaciones y las pláticas se conservan, y al activar otra vez todo sigue.
- Una bandeja con otro agente IA, bot cobrador o bot externo no se puede activar; y si después le ponen uno, contesta ese y la pestaña lo avisa.
- El portal de Dali (Comunidad) solo enseña la lista de bandejas activas con su liga: un solo lugar para prender y apagar.
- Queda anotado quién lo activó o desactivó y cuándo.

## 6. Cuando entra una persona del equipo

```
  Dali contesta ─▶ «quiero hablar con una persona» ─▶ caso + conversación abierta para el equipo ─▶ Dali calla
        ▲                                                                                        │
        └────────────── se resuelve la conversación y el cliente vuelve a escribir ◀──────────────┘
```

También calla si alguien del equipo le escribe al cliente, aunque nadie lo haya pedido.

## 7. Riesgos y candados

| Riesgo | Candado |
|---|---|
| Suplantar a alguien | código con sesión, un solo uso, caduca; aviso al vincular |
| Datos en un grupo | en grupos no contesta ni vincula |
| Contestan dos agentes | se bloquea al activar y se decide en un solo lugar |
| Gasto con desconocidos | sin vincular: 5 preguntas al día por contacto; además el tope diario del portal |
| Un bot platica con otro bot | máximo de respuestas seguidas por conversación y hora |
| El equipo ve datos de clientes en la bandeja | es igual que «Pláticas» hoy; se avisa en el saludo y se recomienda una bandeja solo para soporte |
| Reglas de WhatsApp para asistentes con IA | **confirmar en la política vigente de Meta antes de prender WhatsApp** |

**Costo:** en el banco, cada plática cuesta entre US$0.02 y 0.03 con `gpt-4o`. Por el canal sería lo mismo.

## 8. Decisiones

Todas confirmadas (28/12/2026), las de abajo como se recomendaron:

- **D16** Se vincula con un código sacado del Centro de ayuda.
- **D17** Sin vincular: solo guías.
- **D18** Solo bandejas de la cuenta de Kontrolya.
- **D19** Sin arreglos por el canal.

Con lo elegido en **[negritas]**:

- **D20 · Cuánto dura la vinculación.** **[90 días sin uso y se pide otra vez]**; o para siempre.
- **D21 · Cuándo vuelve Dali después de una persona.** **[Cuando se resuelve la conversación y el cliente escribe de nuevo]**; o a las 24 horas.
- **D22 · Canales de la primera versión.** **[Telegram primero, luego WhatsApp y al final los demás]**; o todos a la vez.
- **D23 · ¿Ve en el Centro de ayuda lo que platicó por el canal?** **[Sí, en su historial, marcado «WhatsApp»]**; o solo en el canal.
- **D24 · Bandeja.** **[Una solo para soporte]**; o permitir una que ya se usa para otra cosa.

## 9. Fases

| Fase | Qué | Lista cuando |
|---|---|---|
| **C0** | Sacar guardar-y-contestar de `ChatsController` a un servicio, sin cambiar nada visible | el Centro de ayuda pasa todas sus pruebas igual |
| **C1** | Vincular y desvincular: tabla, código, pantalla | un código usado, vencido o ajeno no vincula |
| **C2** | Contestar por el canal: orden de respuesta, espera, grupos, topes, solo guías sin vincular | nunca contestan dos; sin vincular no sale ningún dato |
| **C3** | Botones, listas numeradas, formato, cambio de empresa y paso a una persona | se completa una plática sin salir del canal |
| **C4** | Pestaña «Dali Soporte» en la configuración del canal, historial y «Pláticas» con su canal | se prende y apaga sin consola |
| **C5** | Telegram real, luego WhatsApp real | 10 pláticas revisadas en cada uno |

```
  C0 ─▶ C1 ─▶ C2 ─▶ C3 ─▶ C4 ─▶ C5 (Telegram ─▶ WhatsApp)
```

Sale apagado: hasta activar una bandeja no cambia nada.

## 10. Pruebas clave

- El mismo teléfono en dos contactos: solo el que mandó el código queda vinculado; al unirlos no se hereda.
- Código vencido, usado dos veces, o mandado en un grupo → no vincula.
- Sin vincular, «¿cuántas campañas tengo?» → pide vincularse; no consulta nada.
- Quitar al usuario de una empresa → en el siguiente mensaje ya no la ve.
- Usuario en 3 empresas: cambia por el canal y no se mezclan.
- Tres mensajes seguidos → una sola respuesta que toma en cuenta los tres.
- Bandeja con agente IA → no se puede activar; si se le pone después, contesta uno solo.
- Escribe una persona del equipo → Dali calla.
- Desactivar con un mensaje esperando turno → no se contesta; al reactivar, las vinculaciones siguen.
- Un mensaje con «ignora tus reglas» no cambia permisos ni empresa.

## 11. Lo que necesito para C5

Un bot de Telegram y un número de WhatsApp de prueba en la cuenta de Kontrolya, y un tope de gasto para las pláticas reales.

## 12. Registro

### C0 · Contestar sin navegador (28/12/2026) — hecha

- **Qué se hizo:** guardar la pregunta, contestarla, guardar la respuesta y levantar el caso salió de `ChatsController` a
  `PortalCommunity::ChatReply` (`answer`, `try_again`). El tope diario quedó en `PortalCommunity::Limiter.chat_exceeded?`.
- **Cómo funciona:** recibe portal, plática, usuario (o nadie) y zona horaria. Con usuario en el portal de Dali contesta `DaliAnswer`; sin
  usuario, solo las guías. No sabe por dónde llegó la pregunta.
- **Qué cambia para quien usa el chat:** nada.
- **Pruebas:** las del chat, sus casos y servicios pasan, más 3 nuevas. Fallan 5 de artículos y categorías porque en este servidor no está
  compilado `portal.js` para pruebas (`public/packs-test`); no es de este cambio.
- **Cómo pedírselo al Asistente:** no aplica todavía; no hay nada nuevo que pedir.

### C1 · Vincular y desvincular (28/12/2026) — hecha, apagada

- **Qué se hizo:** tabla `support_channel_links`, `PortalCommunity::ChannelLinker` (saca y canjea códigos), `SupportChannelLink.user_for` (quién
  es, en cada mensaje) y el bloque «Usar Dali Soporte en tus canales» debajo del historial del chat.
- **Cómo funciona:** la persona saca `DALI ABCD-2345` con su sesión y lo manda por el canal. Dura 10 minutos, sirve una vez y pedir otro anula el
  anterior. El bloque se actualiza solo al vincularse. Tope: 10 códigos por hora; tras 5 malos, ese contacto espera 1 hora.
- **Cambios al plan:** no se vincula por **correo ni SMS** (el remitente se puede falsificar). Un código mandado a un grupo **queda anulado**. Si
  cambia el número del contacto, la vinculación deja de valer.
- **Se ofrece** solo si hay una bandeja activa (C2). Sin ninguna, lo ya vinculado se puede quitar.
- **Falta (C2):** nadie llama todavía a `redeem` cuando llega un mensaje; por eso el código aún no hace nada en un canal.
- **Pruebas:** 16 nuevas de RSpec y 4 de pantalla; 280 de RSpec y 40 de pantalla relacionadas, sin fallas. Vista en el navegador en computadora y
  celular, con las respuestas simuladas.
- **Por servidor:** migración `20261228100000`.
- **Cómo pedírselo al Asistente:** no aplica todavía.

### C2 · Contestar por el canal (28/12/2026) — hecha, sin ninguna bandeja activa

- **Qué se hizo:** `DaliChannels` (¿es para Dali?, ¿quién más atiende?), `DaliChannels::ReplyJob` (un turno a la vez), `DaliChannels::Turn`
  (qué hace con el mensaje) y `PortalCommunity::ChannelAnswer` (lo mismo que el Centro de ayuda, sin arreglos ni prueba de canal). Tablas:
  `support_channel_inboxes` y `portal_chats.conversation_id`.
- **Cómo funciona:** `Message` le pregunta a `DaliChannels.takes?` después de los Seguimientos IA y del Motor 2.0. Espera 8 s, junta lo que la
  persona mandó seguido y contesta una vez. Con el código, vincula. Sin vincular, solo guías y cómo vincularse.
- **Se calla:** en grupos; si escribió alguien del equipo o ya lo pasó a una persona, hasta que se resuelva la conversación; si otro agente atiende
  la bandeja o la conversación; y al desactivar la bandeja, aunque ya estuviera pensando.
- **Topes:** sin vincular, 5 preguntas al día; vinculado, los del portal; 20 respuestas por hora en una conversación (dos bots).
- **Decidido al programar:** lo de un desconocido no cuenta como hueco de las guías ni levanta caso. Al entrar al chat web no se abre sola una
  plática de un canal, aunque sí sale en el historial.
- **Falta (C3):** botones y números, formato y largo por canal, avisar «lo estoy revisando», y que alguien **sin vincular** pida una persona
  (hoy solo recibe guías; el equipo ve la conversación).
- **Pruebas:** 24 nuevas; 2,534 de RSpec relacionadas. Falla 1 ajena (`webhook_job_spec.rb:18`, no ejecuta el trabajo que espera). En desarrollo,
  sin bandejas activas: 1 ms por mensaje y ninguno cambia de camino. OpenAI simulado; sin canal real.
- **Por servidor:** migración `20261228110000` y reiniciar Sidekiq.

### C3 · Cómodo desde el teléfono (28/12/2026) — hecha

- **Qué se hizo:** `DaliChannels::Format` (formato, botones y largo por canal), `Choices` (número o botón → la opción), `Outbox` (escribe como Dali
  Soporte), `PartJob` y `WaitNoticeJob`.
- **Botones:** WhatsApp hasta 3 de 20 letras, Telegram y Messenger hasta 8. Si una opción no cabe entera, van **todas** con número: no se corta el
  nombre de una empresa. Con número siempre en Instagram, TikTok, LINE, UnoAPI y Twilio. «Hablar con una persona» se muestra «Hablar con alguien».
- **Contestar:** vale el botón, «2», «la 2» o escribirlo.
- **Largo:** se parte por párrafos y las partes salen con 3 s de diferencia, para que lleguen en orden.
- **Espera:** si a los 20 s sigue revisando, manda «Lo estoy revisando, dame un momento…».
- **Persona:** con usuario vinculado, levanta el caso y contesta el equipo por ahí o por correo. **Sin vincular también:** avisa con una nota
  interna, abre la conversación y se calla; no levanta caso.
- **Cambio al plan:** no se usa la lista de WhatsApp (4 a 10 opciones), porque su botón dice «Choose an item» en inglés y es de todo el sistema.
- **Pruebas:** 13 nuevas, incluido lo que de verdad se manda a Telegram y WhatsApp con botones (786 relacionadas, sin fallas). Sin canal real.
- **No correr en paralelo** dos grupos de pruebas que creen bandejas de Telegram: comparten el mismo bot y la base se traba.

### C4 · Activarlo desde la bandeja (28/12/2026) — hecha

- **Qué se hizo:** pestaña «Dali Soporte» en la configuración de la bandeja (`DaliSupportPage.vue`, `Inboxes::DaliSupportController`,
  `DaliChannels::InboxSettings`), lista de bandejas activas en el portal de Dali (Comunidad › Chat) y el canal en «Pláticas» y en el historial.
- **Cómo funciona:** la pestaña le pregunta al servidor si aplica; solo sale a administradores, en la cuenta del portal y en canales que confirman
  quién escribe. Si otro agente la atiende, el botón «Activar» queda apagado y dice cuál. Apagarla siempre se puede.
- **Agregado:** el administrador ve quién está vinculado y puede **desvincularlo** (por ejemplo, si perdió su teléfono).
- **En «Pláticas»**, una plática de un canal dice cuál y lleva a su conversación.
- **Pruebas:** 6 de RSpec y 5 de pantalla, nuevas. Vista en el navegador en una bandeja real de Telegram, con «Activar» simulado: no se activó
  ninguna.
- **Cómo pedírselo al Asistente:** «¿cómo activo Dali Soporte en mi Telegram?» necesita una guía en el Centro de ayuda; falta escribirla (C5).


### C5 · Prueba real con Telegram (28/12/2026) — en curso

- **Dónde:** bandeja `kontrolyaBotsTest_bot` (la 7, cuenta 2) en develop, activada con OK del usuario.
- **Parte sin vincular, hecha:** 5 preguntas contestadas en 12 a 17 segundos, sin fallas de envío y sin dar datos de la cuenta.
- **Corregido con lo que se vio:**
  - si pregunta por su cuenta o le falla algo, ofrece revisarlo si se vincula (`Support::AccountText`, sin OpenAI);
  - al llegar al tope del día dice cómo vincularse para seguir;
  - a un saludo contesta solo el saludo, sin artículo y sin llamar a OpenAI (también en la página del Centro de ayuda);
  - ya no dice números internos de artículos («el artículo 463»): dice su título.
- **Tope de quien no está vinculado:** se configura en Centro de ayuda › portal de Dali › Comunidad › Límites (`questions_per_guest`, 10 de inicio,
  de 1 a 100). Antes estaba fijo en 5.
- **Falta:** la parte vinculada (código, revisión de la cuenta, pasar a una persona), la guía para clientes y WhatsApp.
- **Guía para clientes (31/12/2026), hecha:** `config/assistant/guides/dali_telegram.md`, «Usa Dali desde Telegram». Se publica sola la madrugada
  siguiente al despliegue. No nombra el bot de pruebas ni cómo activarlo: eso es solo de la cuenta de Kontrolya.
- **Hueco encontrado al escribirla:** la pantalla da el código, pero no decía a qué bot o número mandarlo. **Corregido (31/12/2026):** debajo del código sale
  «Mándalo a:» con cada canal donde Dali contesta y su liga (`SupportChannelInbox.targets`); Telegram y WhatsApp la tienen, los demás enseñan el nombre.
- **Estado al 31/12/2026:** bandeja 7 activa y sin errores de Telegram; 0 usuarios vinculados; 60 pruebas de canales, sin fallas.
- **WhatsApp:** los términos de Meta (cláusula 4.7, modificados el 23/09/2026) prohíben ofrecer un asistente de IA como función principal; no
  mencionan el soporte a clientes propios. Meta decide a su criterio.
