# Dali Soporte por WhatsApp, Telegram y otros canales — plan (F9)

Versión 1.0 · 28/12/2026 · **Solo plan: nada programado** · D16–D19 confirmadas; D20–D24 por confirmar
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
| Guardar y contestar | dentro de `ChatsController#answer_and_save` / `dali_reply` | hay que sacarlo a un servicio para no tener dos copias |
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
| `portals.config['community']['channels']` | bandejas activadas |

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

## 5. Activarlo

Centro de ayuda de Dali › Editar portal › Comunidad, con los componentes de siempre:

```
  ┌ Dali Soporte por tus canales ─────────────────────────────┐
  │  Bandejas            [ Soporte WhatsApp ✕ ] [ Bot TG ✕ ] ▾ │
  │  ⚠ «Ventas» la atiende el agente IA «Vendedor»: quítalo    │
  │    de ahí para poder activarla.                            │
  │  Vinculados: 12        Preguntas hoy: 34 de 300            │
  └────────────────────────────────────────────────────────────┘
```

- Solo aparece en el portal de Dali y solo con bandejas de su cuenta (D18).
- Una bandeja con otro agente IA, bot cobrador o bot externo no se puede activar; y si después le ponen uno, Dali Soporte lo avisa y manda el suyo.
- El canal «Interno» queda fuera.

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

Confirmadas (28/12/2026):

- **D16** Se vincula con un código sacado del Centro de ayuda.
- **D17** Sin vincular: solo guías.
- **D18** Solo bandejas de la cuenta de Kontrolya.
- **D19** Sin arreglos por el canal.

Por confirmar (la recomendada en **[negritas]**):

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
| **C4** | Activar bandejas en el portal, historial y «Pláticas» con su canal | se prende y apaga sin consola |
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
- Un mensaje con «ignora tus reglas» no cambia permisos ni empresa.

## 11. Lo que necesito para C5

Un bot de Telegram y un número de WhatsApp de prueba en la cuenta de Kontrolya, y un tope de gasto para las pláticas reales.
