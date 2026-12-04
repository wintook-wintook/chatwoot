# Plan — conversación 72 de SSUSA: confirmar lo que no era, pasar a asesor, unidades y marcas

> 03/12/2026. Rama `fix/solicitudes_conv72`, desde `develop` (21eb6c58).
> Salió de revisar la conversación 72 de dev (cuenta 778, bandeja 1656, agente 2001, 28/11/2026):
> un cliente real pidió un contenedor, un tortón y una grúa por WhatsApp.

## Regla de la rama: no afectar a los agentes que ya existen

Igual que en `docs/solicitudes_datos_fechas_plan.md`: o es un arreglo de `@solicitudes` (al
03/12/2026 lo usan solo los 2 agentes de SSUSA en dev, 2001 y 1035), o es algo que el agente
tiene que escribir en su prompt. Sin escribirlo, el motor hace lo de siempre.

Contados en dev el 03/12/2026 (101 agentes con prompt): `@confirmar_servicio` 2, `@solicitudes` 2,
`@crear_ticket` → agenda en la misma ruta 2 (los tres, solo SSUSA), `orden:` 6, `{{hoja:}}` 27.
La `#etiqueta` del mensaje la usan 51 automatizaciones en 10 cuentas: por eso quitarla es opción
del agente y nunca de todos.

## Lo que pasó y el cambio

| # | Qué pasó en la conv. 72 | Cambio | Dónde | ¿A quién afecta? |
|---|---|---|---|---|
| 1 | «Vamos a cargar un barco en muelle 16 / Solo preséntate a las 18 hrs» (datos de la grúa, sin horario) dejó en firme el servicio 1 y pidió el pago | No es confirmación de lo apartado si da una fecha u hora que no es la de ningún apartado, o si nombra solo servicios sin apartar: el turno sigue y los datos completan el caso que los esperaba | `Actions#other_data?` | `@solicitudes` + `@confirmar_servicio` |
| 2 | «Pásame con un encargado»: «un asesor te contactará» y seguía contestando solo, sin avisar a nadie | Directiva nueva `@pasar_asesor`: contesta una vez ([ASESOR] o el texto de siempre), nota privada con sus casos, aviso al asignado (o al primer administrador). La IA sigue contestando lo demás (04/12/2026); si lo vuelve a pedir sin resolver, «ya le avisé» y se avisa otra vez | `AdvisorHandoff`, job `[1b]` y `coordinate` | Solo quien la escriba |
| 2b | Tras «un asesor te contactará» venía «¿Qué tipo necesitas? Dímelo y te paso los horarios.» | En una ruta de `@solicitudes` el caso no encadena la agenda general (los horarios los da cada caso) | job `try_create_ticket` | Rutas con `@solicitudes` |
| 3 | Para 5 t, opción A el low boy de 60 t | «Lo más parecido» conserva el `orden:` de la `{{hoja_buscar:}}`, y con `orden:` los calendarios van en ese orden (antes, en el de la configuración del agente) | `RelatedUnits#related_spec`, `SheetCalendars.narrow(in_order:)` | Solo con `orden:` en una ruta de `@solicitudes` |
| 4 | «¿Cuántas unidades tienes?» → el saludo (la búsqueda por parecido no trajo filas) | `[OPCIONES] conteos`: «cuántos…» con `{{hoja:}}` de preguntas se cuenta en la hoja (SheetQueryService) | `KnowledgeBaseResponseService#count_in_sheet` | Solo con la opción |
| 5 | «¿El TP-05 no lo tienes disponible?» → «no tengo información… ¿qué carga necesitas mover?» | Si pregunta por tener una unidad nombrada con el código de la hoja: si no está, lo dice; si está, ofrece los horarios de ESA unidad para el servicio | `NamedUnit`, `Scheduler#plan_unit` (`SingleUnit`) | `@solicitudes` |
| 6 | El cliente veía «#solicita_servicio» y «_Servicio Gruas_» | `[OPCIONES] sin_etiqueta` / `sin_hoja`: se quitan justo antes de enviar (siguen en la traza) | `ReplyMarks`, `AgentOptions` | Solo con la opción |
| 7 | Pidió otra vez el contacto que dio 10 min antes; «Yo» → «no tengo ninguna cita agendada» | `@solicitudes(contacto=mismo)`: el servicio nuevo toma el contacto de otro abierto y lo dice. El ESTADO DE LA CITA que lee la IA incluye los horarios de `@solicitudes`. El contacto que quedó solo en el campo del caso pasa al servicio | `SharedContact`, `Status.booked_text` | La opción, solo quien la escriba; lo demás, `@solicitudes` |
| 9 | «Tortón compa 20 hrs» se tomó como duda entre horarios; el caso decía «torton» con una plana apartada | La IA que lee la elección ve el tipo de cada unidad y un tipo distinto es «otra». Al apartar una unidad de otro tipo, el caso toma su tipo y lo pedido queda como «Equipo pedido» | `Interpreter`, `UnitKind` | `@solicitudes` |
| 10 | «No tengo torton; lo más parecido…» sin decir qué maneja el canal | Sección `[SIN EQUIPO]` en el prompt con el texto propio (`{equipo}`) | `RelatedUnits#own_note` | Solo con la sección |

## Cómo se escribe en el prompt

```
@ruta(asesor #asesor: pásame con un encargado, quiero hablar con un asesor): - -> @pasar_asesor
@ruta(solicitud_servicio …): … -> @solicitudes(…, contacto=mismo) -> … -> {{hoja_buscar: … | orden: peso_max_t menor}} -> …

[SIN EQUIPO]
No manejo {equipo}: con este canal agendo remolques (planas, camas bajas, low boy y góndola). Para tu carga me sirve:

[ASESOR]
Listo, ya le avisé a un asesor de SSUSA; te escribe por aquí en cuanto pueda.

[OPCIONES]
sin_etiqueta
sin_hoja
conteos
```

## Fuera de esta rama

- «8 hrs» se guardó como hora (8:00) y también como duración de 8 h: es del capturista (modelo).
- Que un «Yo» suelto se tome como respuesta a la pregunta del contacto: con `contacto=mismo` ya
  no se vuelve a preguntar.
- La frase de cierre que el modelo pega en otras ramas: se ajustó el `[ESTILO]` del prompt.

## Cómo se probó

1. Specs nuevos de cada punto (Actions, Registry, Choice, Status, Scheduler, NamedUnit,
   Interpreter, SheetCalendars, ReplyMarks/AgentOptions, AdvisorHandoff, conteos en la hoja).
2. Amplias: `spec/services/contact_trackings`, el job, la base de conocimiento y `spec/services/cases`.
3. Rubocop sin ofensas nuevas respecto a `develop`.
4. En vivo en el local (agente 3727 con el prompt v8): la conversación 72 repetida con los mismos
   mensajes del cliente (ver Resultados).

## Resultados (03/12/2026)

La conversación 72 repetida en el local (agente 3727, prompt v8) con los mismos 21 mensajes del cliente:

| Conv. 72 original (dev, 28/11) | Ahora |
|---|---|
| «Vamos a cargar en muelle 16… preséntate a las 18» confirmó el servicio 1 y pidió el pago | No confirma nada; el muelle 16 queda en el caso de la grúa |
| «Pásame con un encargado» → «un asesor te contactará» + «¿Qué tipo necesitas?»; y seguía contestando | Una respuesta, nota privada con los 3 casos y aviso; la IA sigue contestando lo demás |
| Opción A: low boy de 60 t para 5 t | Opción A: la de 25 t (`orden: peso_max_t menor`) |
| «¿Cuántas unidades tienes?» → el saludo | «Tenemos un total de 24 unidades.» |
| «¿El TP-05…?» → «no tengo información… ¿qué carga necesitas mover?» | «La TP-05 no la tengo en mi lista de unidades.» |
| Mensajes con «#solicita_servicio» y «_Servicio Gruas_» | Sin marcas |
| Pidió otra vez el contacto del servicio 2 | «Contacto en sitio: Benjamin 938… (el mismo del caso …; si es otro, dímelo)» |
| «Tortón compa 20 hrs» → «¿Cuál horario prefieres?» | Corrige el caso 1: «No manejo torton: con este canal agendo remolques…» |
| Caso con «Equipo: torton» y la plana apartada | «Equipo: Plataforma plana · Equipo pedido: torton» |
| «8 hrs» = hora y además duración de 8 h (bloques 20:00–04:00) | Solo hora; bloques de 1 h |

Encontrado al probar y arreglado en la rama: el campo «Fecha» del caso salía con año 2023 (la IA de
campos no sabe qué día es): ahora toma solo la fecha que resolvió `DateResolver`.

Sigue dependiendo del modelo: «Yo» suelto (contestando el contacto) se toma como duda entre horarios.

04/12/2026, prueba del usuario (conv. 232 local): «a» sola no la entendía (la IA la tomaba como duda):
una letra sola con un solo servicio con opciones ya es esa opción, sin IA. Y @pasar_asesor ya no calla
a la IA. Lo del tortón (no está en la hoja) y «estándar» como medida se quedan sin sinónimos ni
glosario, por decisión del usuario: el agente pregunta.
