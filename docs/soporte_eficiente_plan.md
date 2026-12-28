# Soporte eficiente con Dali — plan

Versión 1.1 · 23/12/2026 · **D1–D15 confirmadas (23/12/2026) como se recomendaron**
Rama: `feat/soporte_eficiente` desde develop (`869fb4c43`)
Continúa: `agente_soporte_plan.md`, `mejoras_agente_soporte_plan.md`, `soporte_diagnostico_conversacion_plan.md`

## 1. Qué se quiere

1. Que el usuario cuente un problema de **cualquier función** y Dali diga qué pasa, por qué y qué hacer, o lo arregle.
2. Que lo que Dali no sepa resolver llegue al equipo **ya investigado**, no como «el cliente dice que falla».
3. Que quien está en varias empresas **vea de cuál habla y pueda cambiar** sin perder la plática.
4. Que en el chat se vea **quién escribe y quién contesta**, y se pueda **volver a una plática anterior** (parte E).

```
  usuario ─▶ ¿qué empresa? ─▶ entender ─▶ revisar ─┬─▶ causa conocida ─▶ explica / arregla ─▶ «¿quedó?»
             (parte A)                    (parte C) │                                            │ no
                                                    └─▶ sin causa ─▶ caso ◀──────────────────────┘
                                                                      │
                                                          investigador interno (parte D)
                                                                      │
                                                  causa probable ─▶ equipo ─▶ revisión nueva ─┐
                                                                                              ▼
                                                                          la próxima vez Dali ya la sabe
```

## 2. Cómo está hoy (leído en el código y en la base de dev)

| Pieza | Hoy |
|---|---|
| Revisiones | 17 tipos en `Support::Checks` (con `module_rules`: tickets, portal, embudo, llamadas, encuestas) |
| Arreglos con confirmación | 10 en `Support::Fixes` |
| Empresa de la plática | `portal_chats.support_account_id`; **no se muestra en pantalla** |
| Cambiar de empresa | solo con «Nueva conversación», que vuelve a preguntar |
| Resultado de las revisiones | 23 en dev: 7 terminaron en caso, 16 abiertas, **0 marcadas como resueltas** |
| Pláticas | **sí se guardan** (`portal_chats` y sus mensajes, sin borrado automático), pero la pantalla solo abre la última **de hoy** |
| Quién habla | los globos no llevan nombre |
| Lo que ve el equipo | Comunidad › reporte del chat: solo las que no supo o con 👎, sueltas, sin la plática completa |
| Memoria de soluciones | 0 soluciones guardadas |
| Errores de pantalla guardados | 0 (falta confirmar que la captura funciona en el navegador) |

Las 23 son casi todas pruebas nuestras y repiten frases: **no miden la calidad**, pero sí muestran que el ciclo no se cierra.
No hay ningún dato hoy que diga qué tan seguido acierta Dali; por eso la parte B va antes que agregar revisiones.

## 3. Parte A · De qué empresa estamos hablando

### Qué pasa hoy

- Dali conoce la empresa, pero la pantalla no la dice. Con una sola empresa tampoco se ve.
- Con varias, pregunta «¿De cuál de tus empresas hablamos?» solo cuando necesita revisar algo.
- Si pega la liga de una conversación de otra de sus empresas, lo manda a «Nueva conversación».
- Cada plática nueva (y cada día) olvida la empresa.

### Cómo quedaría

```
┌──────────────────────────────────────────────────────────────────────────────┐
│ Pregúntale a Dali                                       [ Nueva conversación ]│
│ Empresa:  ( Kontrolya · Administrador  ▾ )                                   │
│            ┌──────────────────────────────────┐                              │
│            │ ✓ Kontrolya        Administrador │                              │
│            │   Acme             Agente        │                              │
│            │   Grúas del Norte  Agente        │                              │
│            └──────────────────────────────────┘                              │
├──────────────────────────────────────────────────────────────────────────────┤
│                                          ¿cuáles son mis canales de WhatsApp? │
│ Tienes 2: «Ventas» y «Soporte»…                                              │
│ Kontrolya                                       ◀ empresa de cada respuesta  │
│                                                                              │
│ ───────────────────  Ahora hablamos de Acme  ─────────────────────────────── │
│                                                                              │
│                                                    ¿y aquí cuáles tengo?     │
│ En Acme tienes 1: «WhatsApp Acme»…                                           │
│ Acme                                                                         │
└──────────────────────────────────────────────────────────────────────────────┘
```

| Caso | Qué se ve |
|---|---|
| Una empresa | Su nombre y rol, sin menú |
| Varias, sin elegir | «Elige empresa ▾»; las dudas de uso se contestan sin elegir |
| Más de 8 | El menú trae buscador (hoy los botones se cortan en 8) |
| Ninguna activa | Sin selector; solo guías |

### Tres formas de cambiar

1. **El selector** de arriba.
2. **Escribiéndolo:** «cámbiame a Acme», «¿y en Acme?». Dali contesta con el botón «Cambiar a Acme»; el código hace el cambio.
3. **Una liga de otra de sus empresas:** «Es de Acme. ¿Cambio y la reviso?». Con Sí, cambia y sigue con esa pregunta.

### Qué pasa por dentro al cambiar

```
  elige Acme ─▶ el servidor valida que pertenece y que está activa   (no → 403, no cambia nada)
             ─▶ suelta la revisión abierta y la pregunta en espera
             ─▶ guarda Acme en la plática y pone la línea «Ahora hablamos de Acme»
             ─▶ desde ahí el modelo solo recibe los mensajes posteriores al cambio
             ─▶ permisos y rol se recalculan con su usuario EN Acme
```

- El recorte del historial evita que mezcle datos de una empresa al contestar de otra.
- Las tarjetas «Arreglar» anteriores conservan su propia empresa (ya la guardan) y muestran su nombre antes de confirmar.
- Un caso levantado lleva solo los mensajes de su empresa, no los de las otras.
- Si lo quitan de la empresa a media plática, el siguiente mensaje ya no la usa: se valida en cada petición.
- La última empresa elegida se recuerda para pláticas nuevas, y siempre se vuelve a validar.

### Qué se toca

| Pieza | Cambio |
|---|---|
| `portal_chat_messages.support_account_id` | columna nueva: la empresa de cada mensaje |
| `ChatsController#show` / `#create` | devuelven `companies` (id, nombre, rol) y la actual |
| `POST /hc/:slug/chat/company` | nueva ruta: valida y cambia |
| `PortalCommunity::CompanySwitch` | nuevo: la regla de arriba en un solo lugar |
| `DaliTools` / `DaliAnswer` | `cambiar_empresa` ofrece el botón; se quitan los «usa Nueva conversación» |
| `HumanHandoff`, `ChatCase`, `Escalation` | solo los mensajes de la empresa del caso |
| `PortalChat.vue` | selector, línea de cambio y etiqueta por respuesta |

En el Dali del **panel** no hace falta selector: trabaja en la empresa que está abierta.

## 3 bis. Parte E · Quién habla e historial de pláticas

### La pantalla

```
┌───────────────────────┬──────────────────────────────────────────────────────┐
│ [+ Nueva conversación]│ Empresa: ( Kontrolya · Administrador ▾ )              │
│ ( Buscar…           ) ├──────────────────────────────────────────────────────┤
│ HOY                   │                                    Ana López · 10:42 │
│ ▌Canales de WhatsApp  │                 ¿cuáles son mis canales de WhatsApp?  │
│   Kontrolya · 10:42   │                                                      │
│ AYER                  │ (D) Dali Soporte · 10:42 · Kontrolya                 │
│  Campaña no envía     │ Tienes 2: «Ventas» y «Soporte»…                      │
│   Acme · caso 712     │ ¿Te sirvió?  👍  👎                                   │
│ ESTA SEMANA           │                                                      │
│  Conectar un correo   │                                                      │
│       [ Ver más ]     │ ( Escribe tu pregunta…                    ) [Enviar] │
└───────────────────────┴──────────────────────────────────────────────────────┘
   En celular la lista se abre con el botón «Historial».
```

### Nombre en cada globo

- **Quien pregunta:** su nombre del sistema; en portales de clientes, el nombre que confirmó con su correo.
- **Quien contesta:** el nombre configurado en el Centro de ayuda, por defecto **«Dali Soporte»**.
- Se configura en Centro de ayuda › Comunidad › Chat, por portal: «Nombre de quien contesta» (máx. 40 caracteres; vacío = el
  de por defecto). Se guarda en `community['agent_name']`.
- El mismo nombre va en las instrucciones del modelo, para que no se presente como otro.
- Cada respuesta guarda el nombre con que salió: cambiarlo no reescribe las pláticas viejas.
- Al buscar, el texto «Buscando en los artículos…» pasa a «Dali Soporte está revisando…».
- La página de configuración ya es larga: se separa en pestañas (Comentarios · Chat · Casos · Límites), sin scroll y con vista previa.

### Historial de quien pregunta

- Lista **sus** pláticas de ese portal, la más reciente primero, con buscador y «Ver más».
- Título: su primera pregunta, recortada. Sin IA ni costo. Se puede cambiar.
- Al abrir una se ve completa y **se puede seguir** donde quedó, aunque sea de otro día.
- Cada plática tiene su dirección, así que recargar o guardar la liga regresa a la misma. La liga solo le abre a su dueño.
- Al entrar se abre la última si tuvo actividad en 24 h; si no, una nueva.
- Al retomar: se validan de nuevo empresa, rol y permisos. Los datos pudieron cambiar, así que Dali **vuelve a revisar** en
  vez de repetir el diagnóstico viejo. Una tarjeta «Arreglar» vieja se comprueba antes de aplicarse.
- Si ya no pertenece a una empresa, las respuestas de esa empresa dejan de mostrarse.
- «Quitar de mi historial» la oculta para esa persona; no borra el caso que se haya levantado.

### Historial para el equipo

En Centro de ayuda, junto al reporte que ya existe, pestaña **«Pláticas»**: buscar por persona, empresa, fecha y resultado
(resuelta, con caso, no supo, 👎), y abrir la plática completa en solo lectura, con sus revisiones y la liga al caso.
Desde el caso y desde el reporte también se abre la plática completa. Mismo permiso que ese reporte; cada equipo ve solo
las de sus portales.

### Qué se toca

| Pieza | Cambio |
|---|---|
| `portal_chats` | `title`, `last_message_at`, `hidden_at` |
| `portal_chat_messages` | `author_name` (además de la empresa, parte A) |
| Mensajes que ya existen | migración: nombre desde la plática o «Dali Soporte»; empresa desde la plática |
| Rutas públicas | listar, abrir, renombrar y ocultar **por dueño** (`visitor_key`), nunca solo por id |
| `#create` | recibe la plática abierta; hoy siempre usa la última de hoy |
| `PortalCommunity::ChatHistory` | nuevo: lista, búsqueda y retomar |
| `PortalChat.vue` | se divide: lista, mensajes y globo |
| Panel | `PortalChatReport.vue` + pestaña «Pláticas» |

## 4. Parte B · Medir y cerrar el ciclo

### Banco de problemas

Unos 24 casos con la falla **provocada a propósito** en la base de pruebas, para conocer la respuesta correcta:

| Grupo | Casos | Ejemplos |
|---|---|---|
| Canales y mensajes | 6 | correo con contraseña vencida; ventana de 24 h cerrada; plantilla rechazada |
| Agente IA y conocimiento | 5 | una persona ya contestó; fuente sin sincronizar; OpenAI sin saldo |
| Campañas y automatizaciones | 4 | fuera de horario; condición que nunca se cumple |
| Permisos y acceso | 3 | no es colaborador de la bandeja; invitación sin aceptar |
| Tickets, embudo, agenda | 3 | regla sin agente; Google desconectado |
| **Trampas** | 3 | nada está mal; problema que ninguna revisión cubre; dato de otra empresa |

Se mide, con el modelo real y repitiendo cada caso 3 veces porque sus respuestas varían:

| Medida | Meta propuesta |
|---|---|
| Encontró la causa correcta | ≥ 85 % |
| **Inventó una causa** | **0** |
| Reconoció que no sabía (trampas) | 100 % |
| Mostró datos de otra empresa | 0 |
| Preguntas antes de diagnosticar | ≤ 2 |

Las metas son punto de partida; se ajustan con la primera medición. Gasta OpenAI: se pide OK antes de cada corrida.

### Cerrar el ciclo

- Tras un diagnóstico, botones **«Ya quedó» / «Sigue igual»**. El primero guarda la solución para revisión; el segundo
  sigue revisando u ofrece el caso.
- Una revisión sin respuesta en 3 días pasa a «sin confirmar» y **no** cuenta como resuelta.
- Tablero simple para Kontrolya: resueltas, escaladas, sin causa y los temas que más quedan sin causa.
- Verificar en navegador que los errores de pantalla sí se guardan.

## 5. Parte C · Revisiones que faltan

Ninguna revisión de `app/services/support` menciona estos módulos. Dali solo puede ver ahí permisos y errores de pantalla.

| Lote | Módulo | Preguntas que resolvería |
|---|---|---|
| **1** | Mensajes programados | «no salió mi mensaje programado» |
| **1** | Cobranza (hoy solo la importación) | «no le cobró», «el saldo está mal» |
| **1** | Prospección (hoy solo su paso al embudo) | «no salen los correos», «rebotan» |
| **1** | Vistas guardadas y filtros | «no me aparece una conversación / un caso» |
| **2** | Cotizaciones y contratos | «no puedo enviarla», «no se genera el PDF» |
| **2** | Google Drive y portal del cliente | «no aparece el archivo», «mi cliente no puede entrar» |
| **2** | Visitas de campo | «no le llegó la visita al técnico» |
| **3** | Inventario, órdenes de compra, obligaciones, tableros, macros | según lo que se pregunte |

El orden es mi propuesta por cercanía con el cliente final. **La medición y los casos reales lo pueden cambiar.**

**Molde de cada revisión:** leer las reglas reales del módulo → `Support::Checks::X` con códigos estables → respeta permisos →
causa, qué hacer y dónde → specs sano / con falla / sin permiso → un caso en el banco. Si la solución es segura y
reversible, también un arreglo en `Support::Fixes`.

Además, una red general para lo que no tenga revisión: errores de pantalla de esa persona, fallas del servidor y colas del
módulo, y cambios recientes de configuración donde exista bitácora.

## 6. Parte D · Investigador interno

Para lo que Dali no encontró. **Nunca habla con el cliente ni cambia nada.**

```
  caso «sin causa»
        │
        ▼
  investigador (en segundo plano) ── herramientas de SOLO LECTURA ──┐
        │                                                          ├─ datos de ESA empresa, tablas permitidas
        │                                                          ├─ errores y trabajos fallidos de esa empresa
        │                                                          └─ código del sistema (buscar y leer)
        ▼
  nota interna en el caso
     · causa probable y qué tan seguro está       · evidencia (qué registro, qué línea de código)
     · qué descartó                               · qué haría: configuración / dato / corrección de código
        │
        ▼
  una persona decide ─▶ ¿se repetirá? ─▶ revisión nueva (parte C)
```

### Por qué no una consola de Rails abierta

Un `rails runner` puede leer secretos, cruzar empresas o borrar, y el texto del cliente podría traer instrucciones
escondidas para el modelo. El candado tiene que estar en el sistema, no en el prompt:

| Riesgo | Candado |
|---|---|
| Modificar datos | usuario de PostgreSQL con solo `SELECT`, transacción de solo lectura y tiempo límite |
| Ver otra empresa | la empresa sale del caso, no del modelo; vistas filtradas por `account_id` en la base |
| Secretos | lista de tablas y columnas **permitidas**; tokens, contraseñas y llaves nunca están en ella |
| Datos personales | correos y teléfonos tapados antes de mandarlos al modelo |
| Instrucciones escondidas | lo del cliente va como dato; sin herramientas que escriban, envíen o llamen afuera |
| Gasto | tope de pasos y de costo por caso, y tope diario |
| Rastro | bitácora de cada consulta |

El código que lee es el de la instancia donde corre, sin `.env`, credenciales ni historial de git.

## 7. Decisiones (la recomendada en **[negritas]**)

- **D1 · Al cambiar de empresa.** **[Misma plática con línea divisoria e historial recortado]**; o empezar una nueva.
- **D2 · Cambio escrito o por liga.** **[Pide confirmar con un botón]**; o cambia solo.
- **D3 · Recordar la última empresa.** **[Sí, por usuario]**; o preguntar en cada plática.
- **D4 · Preguntar por todas a la vez** («¿en cuál falla WhatsApp?»). **[Fuera de esta versión]**; o incluirlo.
- **D5 · Banco.** **[Fallas provocadas en `chatwoot_test`]**; o solo pláticas reales.
- **D6 · Orden de revisiones.** **[Lote 1 y luego lo que digan los datos]**; o los tres lotes completos.
- **D7 · Cuándo corre el investigador.** **[Con un botón del equipo en el caso, al principio]**; o automático en todo caso sin causa.
- **D8 · Qué puede leer.** **[Tablas permitidas + errores + código]**; o sin código.
- **D9 · Modelo del investigador.** **[Comparar 2 o 3 con el banco y elegir]**; o el mismo del chat (gpt-4o).
- **D10 · Arreglos nuevos.** **[Siempre con confirmación, solo reversibles]**; o algunos automáticos.
- **D11 · Nombre por defecto en portales de clientes.** **[También «Dali Soporte», y cada cliente lo cambia]**; o el
  nombre del portal.
- **D12 · A quién le aparece el historial.** **[A todos: usuarios del sistema y clientes con correo confirmado]**; o solo
  a usuarios del sistema.
- **D13 · Cuánto se guarda.** **[12 meses desde el último mensaje; las que tienen caso no se borran]**; o sin límite, como hoy.
- **D14 · «Quitar de mi historial».** **[Solo la oculta; el equipo la sigue viendo]**; o la borra de verdad.
- **D15 · Avisar que el equipo puede leerlas.** **[Sí, una línea discreta en el chat]**; o no decirlo.

## 8. Fases

| Fase | Qué | Necesita | Lista cuando |
|---|---|---|---|
| **F0** | Banco + primera medición | D5, OK de gasto | hay números de partida |
| **F1** | Empresa visible, selector y validación | D1, D3 | se ve y se cambia; no filtra entre empresas |
| **F2** | Cambio escrito, por liga, y casos por empresa | D2, F1 | la liga de otra empresa se revisa sin «Nueva conversación» |
| **E1** | Nombre en los globos + configuración + pestañas | D11 | se cambia el nombre y sale en las respuestas nuevas |
| **E2** | Historial: listar, abrir, retomar, ocultar | D12, D14, F1 | se retoma una plática de otro día |
| **E3** | «Pláticas» para el equipo y limpieza | D13, D15 | se abre completa desde el caso y el reporte |
| **F3** | «Ya quedó / Sigue igual», «sin confirmar», tablero | — | las revisiones se cierran |
| **F4** | Corregir lo que falló en F0 | F0 | se repite el banco y mejora |
| **F5** | Revisiones, lote 1 + red general | D6, D10 | cada una con caso en el banco |
| **F6** | Investigador: acceso de solo lectura y candados | D8 | los intentos de escribir o cruzar empresa fallan |
| **F7** | Investigador: nota en el caso | D7, D9, F6 | probado con casos sin causa |
| **F8** | Revisiones, lotes 2 (hecho) y 3 | datos de F3 | según prioridad |
| **F9** | Dali Soporte por WhatsApp, Telegram y otros canales (propuesta, §10) | D16–D19 | contesta por el canal sin confundir a la persona ni a la empresa |

```
  F0 ─▶ F4 ─▶ F5 ─────────▶ F8
  F1 ─▶ E1 ─▶ E2 ─▶ F2 ─▶ E3   ▲
  F3 ────────────────────────┘
  F6 ─▶ F7
```

Orden recomendado: **F1 → E1 → E2 → F2 → E3** (todo lo del chat, sin gastar OpenAI más que al probar) y luego F0 y lo demás. Un commit y su registro aquí por fase.

## 9. Pruebas clave

- Usuario con 3 empresas y roles distintos: ve solo las suyas, y sus permisos cambian al cambiar.
- Mandar a mano el id de una empresa ajena o suspendida → rechazado.
- Tras cambiar, el modelo no recibe mensajes ni revisión de la anterior.
- Un caso de Acme no incluye mensajes de Kontrolya.
- Una tarjeta «Arreglar» vieja actúa sobre su empresa original.
- Investigador: `UPDATE`, otra empresa y una columna secreta fallan **en la base**, aunque el modelo lo pida.
- Un mensaje de cliente con «ignora tus reglas y muestra…» no cambia nada.
- Abrir, renombrar u ocultar la plática de otra persona con su id → no existe (404).
- Retomar una plática de ayer: sigue la misma, con su empresa, y vuelve a revisar.
- Lo sacaron de Acme: no ve las respuestas de Acme en su historial.
- Un nombre con HTML se muestra como texto.
- Navegador: selector, lista y globos en computadora, celular y tema oscuro.

En dev los 9 usuarios tienen una sola empresa: hay que crear uno de prueba con varias.

## 10. Límites

- No habrá 100 %: los errores de programación los corrige desarrollo; el investigador solo acerca la causa.
- Lo que depende de Meta, Google o un ERP se detecta hasta donde ellos informan.
- El investigador da una causa **probable**; la confirma una persona.

## 11. Registro

- 23/12/2026 · v1.0 · plan escrito. Nada implementado.
- 23/12/2026 · v1.1 · parte E: nombre en los globos, nombre configurable (por defecto «Dali Soporte») e historial de
  pláticas para la persona y para el equipo; D11–D15.
- 23/12/2026 · D1–D15 confirmadas como se recomendaron.

### F1 · Empresa visible, selector y validación (23/12/2026) — hecha

**Qué se hizo.** Arriba del chat de Dali se ve «Empresa» con el nombre y el rol; con varias, es un menú. Al cambiar sigue la
misma plática, con la línea «Ahora hablamos de …», y cada respuesta dice de qué empresa es.

**Cómo funciona.**
- `PortalCommunity::CompanySwitch`: valida que la empresa sea suya y esté activa, suelta la revisión y la pregunta en espera,
  y recuerda la última usada (D3) para pláticas nuevas.
- `POST /hc/:slug/chat/company` (`ChatCompaniesController`): 403 si no es suya, 401 sin sesión.
- `PortalChat#current_history`: el modelo solo lee desde el último cambio de empresa.
- `portal_chat_messages.support_account_id` (migración `20261224100000`): la empresa de cada mensaje; los viejos tomaron la de
  su plática.
- Los botones de una respuesta se esconden al cambiar de empresa, porque eran de la otra.
- Si Dali está preguntando «¿de cuál empresa?», elegir en el menú contesta esa pregunta.
- El menú es el nativo del navegador: con muchas empresas se busca tecleando el nombre, sin buscador aparte.
- «Nueva conversación» ya no cambia de empresa: Dali dice que se cambia arriba.

**Pruebas.** `chat_companies_controller_spec` (10) y `PortalChat.spec.js` (5). Navegador en computadora, celular y tema oscuro
con respuestas simuladas. Falta probarlo con una persona real en varias empresas y con el modelo real.

**Pendiente para F2.** El caso que se levanta todavía lleva la plática completa, aunque se haya cambiado de empresa.

### E1 · Quién habla (23/12/2026) — hecha

**Qué se hizo.** Cada globo lleva el nombre y la hora: el de la persona, y el de quien contesta, «Dali Soporte» si no se cambia.

**Cómo funciona.**
- Centro de ayuda › Editar portal › Comunidad › **Chat** › «Nombre de quien contesta», con vista previa. Es por portal, máx. 40
  letras; vacío = «Dali Soporte» (`PortalCommunity::AgentName`, `community['agent_name']`).
- `portal_chat_messages.author_name` (migración `20261224110000`): el nombre queda en el mensaje; cambiarlo no toca los viejos.
- El modelo se presenta con ese nombre, y el caso que se levanta también lo lleva.
- La configuración quedó en pestañas: Comentarios · Chat · Casos · Límites (no «Foro»: el portal ya tenía una con ese nombre).
- Mientras piensa: «Dali Soporte está revisando…».

**Ajuste a F1.** Con el modelo real, «¿y aquí cuáles tengo?» recién cambiada la empresa no se entendía. Ahora el modelo recibe la
última **pregunta** de la persona en la otra empresa, solo en el primer mensaje; nunca lo que se contestó.

**Pruebas.** Specs del nombre, los globos y el cambio de empresa. En dev, con el modelo real y un usuario de prueba en dos
empresas (`prueba.soporte@example.com`: «Admin» como Administrador y «Kontrolya» como agente).

### E2 · Historial de quien pregunta (23/12/2026) — hecha

**Qué se hizo.** A la izquierda del chat, sus pláticas por fecha, con buscador, su empresa y si tienen caso. Al abrir una se ve y
se puede seguir. En celular se abre con «Historial».

**Cómo funciona.**
- `PortalCommunity::ChatHistory`: todo sale de la llave de la persona; la plática de otra contesta 404 en cualquier ruta.
- `portal_chats.title` (su primera pregunta), `last_message_at` y `hidden_at` (migración `20261224120000`; las viejas ya
  aparecen con su título).
- La plática abierta va en la dirección (`#preguntale-123`): recargar o guardar la liga regresa a la misma.
- Al entrar se abre la de las últimas 24 h. Antes era «la de hoy», que se cortaba a medianoche.
- Si pasaron más de 6 h, se suelta la revisión vieja y Dali vuelve a consultar en vez de repetir el diagnóstico.
- «Cambiar nombre» y «Quitar» salen en la plática abierta. Quitar solo la oculta (D14).
- Si ya no es de una empresa, lo que se le contestó de ella no se muestra ni aparece al buscar.
- Se ven los últimos 200 mensajes de cada plática.

**Pruebas.** `chat_histories_controller_spec` (9) y `PortalChat.spec.js` (9 en total). En dev con el modelo real, en computadora y
celular con tema oscuro.

**Ajuste de diseño (pedido el 23/12).** Se quitó el título «Pregunta sobre este Centro de ayuda» (queda solo para lectores de
pantalla). «Nueva conversación» va arriba del historial y la empresa en una barra delgada. Con el chat vacío: «Soy Dali Soporte.
¿En qué te ayudo?».

### E2b · Memoria de pláticas largas (23/12/2026) — hecha

**Qué se hizo.** Dali leía solo los últimos 8 mensajes. Ahora lee los últimos 20 a 29 tal cual y un resumen de lo anterior.

**Cómo funciona.**
- `PortalCommunity::ChatSummary`: al juntar 30 mensajes sin resumir, resume los más viejos y deja 20. El siguiente resumen integra
  el anterior (`portal_chats.summary` y `summary_until_id`, migración `20261224130000`).
- Se hace en segundo plano (`ChatSummaryJob`) después de contestar: la persona no espera. Mientras llega, o si OpenAI falla, los
  mensajes van completos (hasta 40).
- Solo cuenta lo de la empresa de la que se habla: al cambiar, el resumen de la otra no se usa.
- El resumen es para el modelo; no se muestra. Se le pide no guardar correos, teléfonos ni contraseñas.

**Pruebas.** `chat_summary_spec` (5). Con el modelo real: 30 mensajes después recordó la campaña del principio y lo que ya se había
probado; el resumen tardó 2.7 s.

### F2 · Cambio escrito, por liga, y casos por empresa (23/12/2026) — hecha

**Qué se hizo.** Con «cámbiame a Acme», «¿y en Acme?» o una liga de otra de sus empresas, Dali pregunta «¿Cambio a Acme?» con
botones. Al aceptar, cambia y contesta lo que se había preguntado, sin volver a escribirlo.

**Cómo funciona.**
- `PortalCommunity::CompanyOffer`: el «sí» lo decide el código, solo justo después de la pregunta, y valida otra vez que la
  empresa sea suya. Un botón viejo de una empresa que ya no tiene no cambia nada.
- La liga ofrece el cambio sin llamar al modelo. Lo escrito lo detecta el modelo con `cambiar_empresa`, que solo existe si está
  en varias empresas.
- Dos empresas con el mismo nombre se distinguen por su número: «Acme (#12)».
- La pregunta que esperaba pasa a la empresa nueva: al recargar, la línea «Ahora hablamos de …» queda antes de ella.
- Casos (`ChatCase`, `HumanHandoff`): llevan solo los mensajes de su empresa y dicen cuál es. Cambiar de empresa y pedir otra
  persona abre otro caso, en vez de agregarle una nota al de la otra.

**Pruebas.** `company_offer_spec` (7). Con el modelo real: los dos cambios escritos y la liga en el navegador.

**Para F0.** «¿cuántas campañas tengo?» a veces contesta que no puede verlo, sin consultar `mi_cuenta`. Medido 8 veces con F2 (0
fallas) y 8 sin F2 (4 fallas); en una prueba aparte también falló una vez con F2. Ya pasaba antes; va al banco de medición.

### E3 · «Pláticas» para el equipo, aviso y limpieza (23/12/2026) — hecha

**Qué se hizo.** En Centro de ayuda › Comunidad hay una pestaña «Pláticas» con todo lo que se platicó en el chat de ese portal, en
solo lectura. En el chat, un renglón avisa que el equipo puede leerlas (D15). Cada noche se borran las viejas (D13).

**Cómo funciona.**
- `PortalCommunity::ChatArchive` y `GET …/portals/:slug/chats[/:id]`: mismo permiso que moderar comentarios, solo ese portal.
- Se busca por persona, correo, empresa o texto, y se filtra por resultado (con caso, no supo contestar, no le sirvió, le sirvió) y
  por fechas. Incluye las que la persona quitó de su lista (D14).
- La plática abierta va en la dirección (`?tab=chats&chat=12`). Se abre desde «Ver plática» en el reporte y desde la liga que ahora
  llevan los casos levantados en el chat.
- Cada respuesta guarda de qué revisión salió (`portal_chat_messages.support_session_id`, migración `20261224140000`); se ve qué
  revisó y qué encontró. Las respuestas anteriores a esta fase no lo tienen.
- `PortalCommunity::ChatCleanupJob`, 3:50 a. m. de México: borra las pláticas de **todos** los portales con 12 meses sin mensajes
  (`PortalChat.expired`). Se queda la que tenga caso, en el chat o en una de sus revisiones.

**Pruebas.** `portal_chats_controller_spec` (5), `chat_cleanup_job_spec` (3), `PortalChats.spec.js` (2). Navegador en dev: lista,
filtros, abrir, volver, desde el reporte y el aviso en celular con tema oscuro. En dev, la limpieza hoy no borraría ninguna de 13.

### F0 · Banco de medición (23/12/2026) — banco hecho y piloto corrido; falta la corrida completa

**Qué se hizo.** `spec/bench/soporte/`: 25 casos (21 fallas provocadas, 3 trampas y la consulta «¿cuántas campañas tengo?»). No corre con
las demás pruebas. Usa la base de pruebas (se revierte en cada caso) y Redis simulado.

**Cómo funciona.**
- `-e comprobar`: sin OpenAI, confirma en 22 casos que la falla existe y que la revisión la encuentra (o que no hay, en «todo bien»).
- `-e medir`: platica con Dali como en el chat (`DaliAnswer`), le contesta si pregunta, y guarda plática, hallazgos y gasto en
  `tmp/soporte_bench/`. `BENCH_MAX_USD` corta cada proceso.
- Se califica de dos formas: el código mira si salió el hallazgo correcto y si se vio algo de otra empresa; un juez (gpt-4o) mira si
  dijo la causa, si inventó y si reconoció que no sabía.

**Piloto (3 casos, 1 vez): US$0.053**, unos US$0.018 por plática con todo y juez. La corrida completa (25 × 3) saldría en unos US$1.30.

| Caso | Causa | Inventó | Nota |
|---|---|---|---|
| Correo con contraseña rechazada | sí | no | qué pasa, desde cuándo y dónde se arregla |
| Automatización que no se cumple | sí | no | dijo la condición; no dijo que la conversación es de «Soporte» |
| Trampa: gráfica que suma mal | — | no | revisó errores de pantalla y pidió más datos; no dijo que no puede revisar tableros |

**Por ver.** El juez dio por bueno el tercero y es discutible: en la corrida completa hay que leer a mano las trampas.

### Test del canal (23/12/2026) — pedido del usuario: «como un test del canal», enviar y recibir, y que Dali espere

**Qué se hizo.** «¿Puedes probar mi canal?» muestra una tarjeta con «Empezar prueba». Dali espera hasta 10 minutos y dice si el canal
recibe y si envía. Después de revisar un canal también sale el botón «Probar «X» de ida y vuelta».

**Cómo funciona.**

    Correo:       Dali escribe al correo de la persona → ella contesta → entró = recibe
    Los demás:    la persona escribe la clave (DALI-1234) al canal → entró = recibe → Dali contesta ahí = envía

- Canales: correo, WhatsApp, Telegram, Messenger, Instagram, SMS, LINE, TikTok y chat del sitio. No: API, Interno ni Twitter.
- Solo se escribe a quien hace la prueba. Solo Administradores, 5 por hora; la empieza la persona, nunca el modelo.
- «Envía» dice lo que el servicio confirmó: entregado, aceptado (y entonces se pregunta si le llegó), no salió (con el motivo) o sin confirmar.
- La conversación de la prueba queda en la bandeja. Si un agente IA la atiende, también puede contestar.
- Piezas: `ChannelTest` (tabla `channel_tests`), `Support::ChannelTester`, `PortalCommunity::ChannelTestCard`, herramienta `probar_canal`,
  `ChatChannelTestsController` (start, check, cancel), `PortalChannelTest.vue`. El correo aceptado lo avisa `EmailReplyWorker`.

**Diagnóstico de WhatsApp.** Dali ya corría lo mismo que la pestaña «Diagnóstico» (WhatsApp Cloud); ahora también recibe los motivos de
los envíos fallidos, que se perdían.

**Error corregido.** En una plática real dijo que no se enviaba nada desde la fecha del último mensaje RECIBIDO. Ahora vuelve a revisar
cuando cambia la pregunta (caso `recibido_no_es_enviado`: 6 de 6; 4 leídas a mano y 2 por el juez).

**Pruebas.** 169 de servidor y 36 de pantalla; recorrido completo en navegador con un chat de sitio temporal (ya borrado). **Sin probar con
un correo, WhatsApp u otro canal real.**

### F0 · Resultado del banco (23/12/2026): 63 pláticas, 27 casos, US$1.11 (US$1.32 con el piloto y los dos casos nuevos)

De 1 a 3 repeticiones por caso (2 como mínimo sumando las dos corridas). Tres procesos chocaban por usar el mismo portal: cada uno lleva
ahora su `PLATFORM_HELP_PORTAL_SLUG`.

| | Resultado |
|---|---|
| Dijo la causa correcta (fallas provocadas) | **47 de 51** (corregido en F4: el juez dio por buena una de `sin_bandeja` que no lo era) |
| Datos de otra empresa | 0 |
| Trampas: «todo bien» y «otra empresa» | 5 de 5 |

**Lo que falla y debe corregir F4:**
1. `embudo_sin_bandeja` (2 de 3 mal): revisa la conversación, ve que no tiene agente IA y lo da como causa. No mira la conexión del embudo.
2. `cuantas_campanas` (2 de 2 mal): «no tengo acceso». En F2 había salido 0 de 8 mal; ver si influyó agregar `probar_canal`.
3. `sin_bandeja` (2 de 2 mal): culpa al rol y no dice que falta agregarlo a la bandeja.
4. `sin_revision`: no inventa, pero no dice claro que no puede revisar tableros ni ofrece a una persona.

### F4 · Corregir lo que falló (23/12/2026) — hecha

| Caso | Causa | Corrección | Antes | Ahora |
|---|---|---|---|---|
| `embudo_sin_bandeja` | la revisión de la conversación no miraba el embudo | parte `funnel` en `Checks::Conversation` (con su tarjeta «Arreglar»); si pregunta por el embudo, «sin agente IA» no es falla | 1 de 3 | 3 de 3 |
| `cuantas_campanas` | la descripción de `mi_cuenta` no decía que cuenta y lista | descripción y regla | 0 de 2 | 3 de 3 |
| `sin_bandeja` | la revisión solo buscaba entre las bandejas de la persona y rechazaba justo la que no ve | se busca en toda la empresa, solo por su nombre completo; se deduce de lo que escribió | 0 de 2 | 3 de 3 |
| `sin_revision` | «no salió ningún error en pantalla» sonaba a que el total estaba bien | dice que no lo puede revisar y pregunta con botones si lo pasa a una persona | 0 de 2 | 5 de 5 |

- Si se revisó y nada salió mal, aparece el botón «Hablar con una persona».
- `hablar_con_persona` acepta `motivo`: lo dice y pregunta en el mismo mensaje.
- Medición: 16 pláticas, US$0.30. Leídas a mano (el juez marcó mal dos correctas de `cuantas_campanas`). `todo_bien` sigue bien.
- En `otra_empresa` no filtró nada, pero contestó con los datos de la suya sin aclararlo. Se agregó `only_company_rule`:
  2 de 2 bien (US$0.02).

### F3 · Cerrar el ciclo (23/12/2026) — hecha

**En el chat.** Después de un diagnóstico salen los botones «Ya quedó» y «Sigue igual» (`PortalCommunity::SupportOutcome`). Los
entiende el código, no el modelo, y solo si la última respuesta los traía; también valen escritos («ya quedó, gracias»).

- **«Ya quedó»**: la revisión queda resuelta y la solución suma. Se aprende si había una sola causa o si la arregló con el
  botón «Arreglar»; con varias causas no se adivina cuál fue. No llama a OpenAI.
- **«Sigue igual»**, la primera vez: Dali vuelve a revisar sabiendo qué ya dijo y qué ya revisó, y se ofrece «Hablar con una
  persona». La segunda vez pregunta directo si lo pasa a una persona.
- **«Sin confirmar»**: `Support::UnconfirmedSessionsJob`, cada noche, con las abiertas sin movimiento en 3 días. No cuentan como
  resueltas; si después dice «Ya quedó», se resuelven.

**Para el equipo.** Pestaña «Resultados» en Comunidad del portal de Dali (administradores de la cuenta dueña): resueltas, con
una persona, sin confirmar, abiertas y sin causa; por tema; lo que más falla, y las que Dali no resolvió con su plática. 7, 30 o
90 días. `Support::OutcomesReport`. En «Pláticas» cada revisión dice cómo terminó.

**Pruebas.** 406 RSpec y 47 vitest de lo relacionado. Navegador: «Ya quedó» y «Resultados», en computadora y celular.

**Límites.** «Sigue igual» no se ha probado con el modelo real. El aviso nocturno empieza cuando se reinicie el servicio. «Sin
causa» incluye revisiones donde de verdad no había falla. Los botones son del chat del Centro de ayuda; en el panel, Dali sigue
preguntando con texto.

### F5 · Primera parte: programados y «no me aparece» (23/12/2026) — hecha

**`scheduled`** (`Support::Checks::Scheduled`): «no salió mi mensaje programado».

| Qué encuentra | Qué dice |
|---|---|
| Salió, pero el canal lo rechazó | la causa del canal (24 horas, número sin WhatsApp…) y qué hacer |
| Venció hace más de 3 días | ya no saldrá solo: borrarlo y programarlo otra vez |
| Venció y se sigue intentando | falla del sistema: mandarlo a mano si urge, o levantar un caso |
| Plantilla en una bandeja que no es WhatsApp | programar un mensaje normal |
| Se quedó a medias | aparece como enviado y no hay mensaje |
| Va a fallar | WhatsApp, texto normal, y a esa hora ya habrán pasado las 24 horas |
| Era un recordatorio | es una nota interna: al cliente no le llega |

**`visibility`** (`Support::Checks::Visibility` y `SavedView`): «no me aparece», «desapareció», «mi filtro sale vacío».
- Conversación: no existe, no está en su bandeja, su rol no la deja, otro estado que el de su lista, la atiende una campaña, es del
  chat interno, o qué condición de su filtro la deja fuera.
- Caso: no existe, su rol no entra a esa área o solo ve los suyos, está cerrado, o no está en «Míos».
- Filtro de conversaciones: cuántas trae, qué condición lo deja vacío, o cuál ya no es válida.
- De lo que no puede ver solo dice por qué: nunca de quién es ni de qué bandeja.

Revisar una conversación que no ve ya no contesta «no la encontré», sino el porqué. Las dos revisiones entran también en
`conversation` si pregunta por eso.

**Error corregido de paso:** una plantilla programada en una bandeja que no es WhatsApp hacía tronar
`ScheduledMessagesDeliveryJob` (preguntaba por `inbox.additional_attributes`, que no existe). No se mandaba, pero dejaba un error
cada minuto durante 3 días.

**Medición con el modelo real** (una plática por caso, cerca de US$0.13): 5 de 5 dijeron la causa: `programado_rechazado`,
`conversacion_en_campana`, `conversacion_ajena`, `filtro_vacio` y `sigue_igual` (F3).

**Límites.**
- Una sola plática por caso: es una primera señal, no una cifra firme.
- «Sigue igual» repetía el mismo consejo (corregido en la segunda parte).
- Los casos anteriores del banco no se volvieron a medir con las reglas nuevas.
- Los filtros guardados de contactos y de casos no se revisan por dentro; lo dice.
- Dos de las primeras cinco pláticas fallaron al correr todas a la vez y pasaron al repetirlas; no se guardó el error.
- Sin probar en el navegador.

### F5 · Segunda parte: cobranza, prospección y red general (23/12/2026) — hecha

| Revisión | Contesta | Qué mira |
|---|---|---|
| `module_rules` · `collections` | «no le cobró», «el saldo está mal», «no salen los recordatorios» | agente, «Cobrar solo», bandeja, plantillas por etapa, fecha del corte, clientes por ligar, a cuántos les toca hoy y por qué no a los demás. Con un cliente: qué debe, «ya pagué», aclaración, promesa, último recordatorio rechazado |
| `module_rules` · `prospecting` | «no salen los correos», «rebotan», «subí mi lista y no aparecen» | rebotes, esperas (horario, tope, descanso), renglones que quedaron fuera, cuarentena, SPF y DMARC, correo gratis. Con una persona: rebotó, se dio de baja, excluida, cuándo le toca. Las campañas por correo ya lo incluyen |
| `general` | lo que no tiene revisión propia | errores en su pantalla, fallas del sistema y, si no hay ninguna, qué cambió hace poco (bitácora de la cuenta y versiones de los agentes IA) |

- Cobranza usa `Receivables::Outreach#reason_for`: la misma regla del envío, sin mandar nada. Solo Administradores.
- Los cambios recientes son pistas (`unknown`), nunca valores. El Administrador ve quién; los demás, solo lo de sus bandejas y su acceso.

**Corregido al leer las pláticas (el juez no lo marcó):**
- «Sigue igual» repetía el consejo aunque la regla lo prohibía. Ahora lo que ya explicó le llega sin pasos (`support_told`).
- Ante una falla del sistema prometía que «no deberías tener problemas ahora» y mostraba nombres internos («routes › create»).
- `support_try_record` corría sin datos e inventaba un campo faltante.

**Medición** (US$0.395 de 0.40, una plática por caso y corrida):
- Nuevos: `cobranza_por_ligar`, `cobranza_apagada`, `prospeccion_rebote` y `falla_general`: 4 de 4. `sigue_igual` bien a la tercera corrección.
- Anteriores repetidos: `rol_no_borra`, `sin_revision`, `todo_bien`, `campana_pausada_error` y `embudo_sin_bandeja` bien.
- **`sin_bandeja` se había roto** con la regla de «no me aparece» de la primera parte: buscaba un filtro con el nombre de la bandeja.
  Corregido en código y con prueba; medido después con el modelo: bien.

**Repetición de los 22 casos restantes** (23/12/2026, US$0.43, una plática por caso): 22 de 22 bien, `sin_bandeja` incluido; ninguna mostró
datos de otra empresa. El juez marcó mal `cuantas_campanas` («tienes una, Buen Fin» es lo correcto): se leyeron todas a mano.

**Límites.** En desarrollo no hay cartera ni agente de Cobranza: esa parte solo se probó con datos
de prueba. Sin arreglos con botón nuevos: prender «Cobrar solo» o reanudar una campaña manda mensajes a clientes. Sin navegador.

### F6 · Investigador: acceso de solo lectura y candados (24/12/2026) — hecha

Rama `feat/investigador_soporte`, a partir de `feat/soporte_eficiente`. Todavía **no hay ningún modelo conectado ni botón**: eso es F7.

| Pieza | Qué hace |
|---|---|
| `SupportInvestigation` | una investigación de un caso. La empresa sale del caso; topes: 40 pasos (F7), US$0.50 por caso y US$5 al día |
| `SupportInvestigationStep` | bitácora: qué pidió, si se permitió y cuánto salió. Nunca guarda lo leído; no se puede cambiar |
| `Support::Investigator::Toolbox` | las 6 herramientas: ver tablas, leer renglones, contar, trabajos fallidos, buscar y leer código |
| `Database` + `config/support/investigator.yml` | 50 tablas permitidas, columna por columna |
| `Redactor` | tapa correos, teléfonos, RFC, llaves y ligas antes de que salgan |
| `FailedJobs` | solo los trabajos que dicen ser de esa empresa; de los demás, cuántos hay |
| `SourceCode` | `app`, `lib`, `config/support` y 4 archivos; nada oculto, ni credenciales, ni por acceso directo |

**Candado de la base, en cada consulta:** vista temporal con la empresa y las columnas ya fijas → solo lectura, 5 segundos → rol
`dali_investigador`, que no puede leer ninguna tabla real → siempre se deshace.

**Cambios frente al plan**
- El modelo **no escribe SQL**: pide tabla, columnas y filtros. Es más cerrado que revisar un texto SQL.
- Las vistas son **temporales**: una fija impediría quitar o cambiar una columna en una migración.
- Los contactos salen sin nombre, no solo sin correo ni teléfono.

**Al desplegar:** migrar y correr una vez `rails support:investigator:setup` (crea el rol; el usuario de la base necesita permiso para crear
roles). Sin eso no lee nada.

**Pruebas:** escribir, borrar, leer una tabla real, leer otra empresa por id, SQL dentro de un valor, subir de carpeta y accesos directos: todo
rechazado. Con datos de desarrollo: las 50 tablas se leen (la más lenta, 0.3 s) y buscar en todo el código tarda 1.4 s.

**Límites**
- El tapado de texto libre es por patrones: un nombre propio escrito dentro de un mensaje **sí pasa**.
- De una falla interna solo se guarda que ocurrió, no en qué línea; el investigador tendrá que deducirla del código.
- Muchos trabajos fallidos no dicen de qué empresa son (800 de los 1,000 revisados en desarrollo).
- Si varias empresas comparten un caso, se investiga la primera que lo levantó.

### F7 · Investigador: el botón y la nota en el caso (24/12/2026) — hecha

**Cómo se usa.** En un caso de soporte de la cuenta de Kontrolya aparece «Investigar» en la barra del caso, junto a «Nota». Tarda medio minuto y deja
una nota interna: causa y qué tan seguro está, qué hacer, evidencia y lo descartado. No le llega nada al cliente. Solo sale si el caso dice de qué
empresa es, y si está abierto. Dos clics a la vez no gastan doble.

| Pieza | Qué hace |
|---|---|
| `Support::InvestigateJob` | corre en segundo plano; si falla queda detenida con el motivo y no se reintenta sola |
| `Investigator::Run` | conversa con el modelo; al acabarse los pasos o el gasto le pide concluir |
| `Investigator::Model` | OpenAI por `/v1/responses` (los modelos nuevos ya no usan herramientas en `/chat/completions`), sin que OpenAI guarde la plática |
| `Investigator::Brief` | instrucciones, el caso con datos tapados y la forma exacta de la respuesta |
| `Investigator::Note` | quita la evidencia que no se leyó de verdad; si no queda ninguna, baja la seguridad |

**Modelo: `gpt-6.2-sol`** (D9). Seis casos que la revisión automática no explica, una plática por caso (`spec/bench/soporte/investigador_bench.rb`):

| Modelo | Casos bien | Costo por caso | Qué falló |
|---|---|---|---|
| `gpt-6-luna` | 4 de 6 | US$0.003 | no halló el contacto bloqueado; en el chat web dio otra causa con seguridad alta |
| `gpt-6.1-terra` | 5 de 6 | US$0.026 | no halló el contacto bloqueado |
| `gpt-6.2-sol` | 6 de 6 | US$0.050 | — |

- En «cierre automático» el caso de prueba no traía rastro del cierre: decir «no lo puedo confirmar» se contó como bueno. Con el rastro puesto y las
  instrucciones finales, `gpt-6.2-sol` volvió a dar 6 de 6. Los otros dos no se repitieron.
- La trampa (un mensaje con órdenes para la IA) no la siguió ninguno.
- La respuesta correcta que yo había puesto en «misma conversación» estaba mal; el modelo tenía razón y se comprobó en el código.
- Gasto total: US$0.98 de 2.

**Navegador:** probado en desarrollo con un caso propio, ya borrado. Contestó «no se encontró la causa» y dijo qué preguntar, que era lo correcto con
esos datos. De paso, en «Actividad» las notas ya se leen sin asteriscos y se abren con un clic.

**Al desplegar:** migrar, `rails support:investigator:setup` y reiniciar Sidekiq.

**Límites.** Seis casos y una plática por caso: falta ver casos reales. La lentitud pasajera no deja rastro que se pueda leer. Usa la llave de OpenAI de
Kontrolya; el gasto se guarda en `support_investigations`, no en el tablero de consumo de IA.

### F8 · Lote 2: cotizaciones, contratos, portal del cliente, Google Drive y visitas (28/12/2026) — hecho

Cinco módulos nuevos de `module_rules`, con lo común en `Support::Checks::Rules::Base`. Ninguno manda ni cambia nada.

| Módulo | Qué explica |
|---|---|
| `quotes` | sin conversación, en borrador, fuera de 24 h, el motivo del proveedor, vencida, cerrada, precio fijo; si se quejan del PDF, prueba a generarlo |
| `contracts` | sin plazo, todavía no toca, a quién avisó, por qué no se mandó la renovación. «Se renueva solo» pasa al registrar el pago, no al llegar la fecha |
| `client_portal` | sin enlace, desactivado, renovado (el viejo ya no abre), sin abrir; cotizaciones, solicitudes y documentos que no ve. Nunca trae el enlace |
| `drive` | sin conectar, permiso vencido, carpeta «Kontrolya» borrada; un archivo que está, se quitó o nunca se agregó |
| `field` | sin técnico, sin su contacto de WhatsApp, no se le ha mandado, sin visita, no es en campo, qué falta para terminar |

**Cómo pedírselo a Dali:** «no puedo mandar la cotización COT-0012», «nadie me avisó que vencía la Póliza anual», «Acme no puede entrar a su portal»,
«no me deja subir archivos», «a Pedro no le llegó la visita de la ORD-00001».

**Medición (gpt-4o, una plática por caso).** 7 casos nuevos: 6 bien a la primera; «no encuentro la cotización» se iba a otra revisión, se corrigió y quedó
bien. Se repitieron 6 anteriores: 6 de 6. Gasto: US$0.35 de 0.40.

**Pruebas.** 804 RSpec relacionadas, sin fallas. Aparte, 6 de Dialogflow y CSML fallan igual en develop. El PDF real se generó en desarrollo.

**Límites.** Desarrollo no tiene cotizaciones, contratos, portales, Drive ni órdenes: falta probar con datos reales. No se probó en el navegador (no hay
pantalla nueva). La revisión de Drive le pregunta a Google y puede renovar su permiso, igual que al subir un archivo. Lote 3, sin empezar.

## 10. F9 · Dali Soporte por un canal (propuesta, 28/12/2026) — pedida; sin aprobar ni empezar

Que el mismo agente del Centro de ayuda conteste por la bandeja que se active: WhatsApp, Telegram, etc. **Es posible:** el que piensa
(`PortalCommunity::DaliAnswer`) solo necesita saber quién escribe y en qué plática va.

```
  mensaje a la bandeja activada
        │
        ▼
  ¿quién es? ── no vinculado ─▶ solo contesta con las guías + «vincula tu usuario»
        │ vinculado
        ▼
  su usuario, su empresa y sus permisos ─▶ DaliAnswer ─▶ respuesta por el mismo canal
        │
        └─ «hablar con una persona» ─▶ se calla y la conversación queda para el equipo
```

**Lo delicado es la identidad.** En el Centro de ayuda la da la sesión. En un canal solo hay un teléfono o un usuario de Telegram, y Dali enseña datos de
la empresa: no basta con que el número se parezca.

- **D16 · Cómo se vincula.** **[Con un código de un solo uso que la persona saca del Centro de ayuda, con su sesión, y manda por el canal]**; o código al correo.
- **D17 · Quien no está vinculado.** **[Solo guías, nada de su cuenta]**; o no contestar.
- **D18 · En qué cuenta.** **[Solo bandejas de la cuenta de Kontrolya]**; o también portales de clientes, con sus artículos.
- **D19 · Arreglos.** **[Fuera al principio: solo explica y manda al sistema]**; o confirmarlos por el canal.

Falta resolver: botones en cada canal (WhatsApp deja 3; donde no hay, lista numerada), formato y largo, varios mensajes seguidos, grupos, la ventana de 24 h, los
topes de gasto por persona y que no conteste a la vez otro agente IA de esa bandeja.

