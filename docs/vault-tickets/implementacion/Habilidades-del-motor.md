# Habilidades del motor 2.0 y dónde se usan

> Registro vivo (desde 2026-12-15). Antes de cambiar una habilidad, aquí se ve a qué agentes y campañas les llega el
> cambio, qué pantallas la configuran y por dónde se guarda. Al agregar o cambiar una habilidad, se actualiza esta tabla
> en el mismo commit.

## Reglas (acordadas con el usuario el 2026-12-15)

1. **Las habilidades son compartidas** (`app/services/motor2/skills/`): viven una sola vez en el motor y las usan todos
   los agentes y campañas. No se copian por agente.
2. **El comportamiento de cada agente es su configuración** (`app/services/motor2/functions/`): qué habilidades prende,
   sus preguntas, sus mensajes, su pantalla. Eso se cambia solo en ese agente; a otro, solo si se pide.
3. **Una corrección** (algo que estaba mal) en una habilidad aplica a todos los que la usan, sin candado por agente.
4. **Un cambio de comportamiento** (la habilidad hace algo distinto) va primero al agente del reporte y se extiende a
   los demás después de probarlo en cada uno.
5. **Pruebas antes y después de cada cambio**: las automáticas de todos los agentes (`spec/services/motor2`,
   `spec/requests/api/v1/accounts/ready_agents_spec.rb`, `spec/services/tracking_campaigns`) y las pláticas fijas con
   OpenAI real de los agentes que usan la habilidad (transacción deshecha):
   `bundle exec rake "motor2:revision[CUENTA]"` (o `[CUENTA,prospectos|clientes|campanas]`). Las pláticas están en
   `config/motor2/revision.yml`; al corregir o mejorar una habilidad se agrega su plática ahí. La IA no contesta igual
   cada vez: si algo falla, se corre otra vez antes de concluir.
6. **Al terminar se le entrega al usuario la lista** de agentes y campañas que usan la habilidad cambiada (de la tabla
   de abajo), con qué probar a mano en cada uno.
7. **Si la mejora pide algo nuevo en la pantalla**, se sigue la «Ruta de un ajuste» completa: si falta un paso, el ajuste
   se ve en la pantalla pero no se guarda (así se perdían «Al calificar» y los mensajes finales de Seminuevos Valera).

## Las habilidades

| Habilidad (clave) | Qué hace | Campañas | Prospectos | Clientes | Cobranza | Pieza de pantalla |
|---|---|:-:|:-:|:-:|:-:|---|
| Buscar en fuentes (`knowledge`) | Predefinidas, Catálogo, hojas, documentos, foro, CONTPAQi | ✅ (no Encuesta) | ✅ si contesta dudas | ✅ | — | Fuentes de «Qué sabe» |
| Citas (`appointments`) | Horarios, agendar, mover, cancelar; tipo de cita o calendarios | ✅ con cita | ✅ al calificar | ✅ por área | — | `AppointmentTypePicker`, `AfterHandoff` |
| Cotizar (`quote`) | Cotización en borrador o se la manda | ✅ Vender productos | ✅ | ✅ comercial | — | `QuoteMode`, `QuoteFollow`, `PriceQuote` |
| Recomendar (`recommend`) | 2 o 3 productos del Catálogo con precio y foto | ✅ Vender productos | ✅ | ✅ comercial | — | «Cómo ofrece» |
| Pasar a una persona (`handoff`) | Pasa la plática a alguien; si nadie contesta, avisa y escala la bandeja | ✅ | ✅ | ✅ | ✅ | `RelayPicker` (campañas), `InboxEscalation` |
| Archivos (`files`) | Manda archivos e imágenes del agente | ✅ | ✅ | ✅ | ✅ | `AgentFiles`, `CampaignFiles` |
| Datos del cliente (`data`) | Pide y guarda datos | ✅ | ✅ | ✅ | ✅ | Datos a juntar |
| Encuestas enviadas (`survey_invites`) | Encuestas pendientes; guarda lo que conteste | ✅ | ✅ | ✅ | ✅ | — (módulo Encuestas) |
| Etiquetas (`tags`) | Etiquetas de la conversación | ✅ | ✅ | — | — | — |
| Despedida y cierre (`finish`) | Cómo termina la plática | — | ✅ | — | ✅ | Mensajes finales |
| Plática guiada (`conversation`) | Lo que toca ahora | ✅ | ✅ | ✅ | ✅ | — |
| Calificar (`qualify`) | Preguntas y calificar | — | ✅ | — | — | «Al calificar» |
| Inventario de unidades (`units`) | Autos, lotes, casas con rangos y fotos | — | ✅ | — | — | «Cómo ofrece», tipos de unidad |
| Campaña (`campaign`) | Oferta, liga, palabra clave, relevo | ✅ | — | — | — | Asistente de campañas |
| Preguntas al interesado (`lead`) | Hasta 4 preguntas a quien ya mostró interés, antes de pasarlo o agendar; a las 3 h sin respuesta se pasa | ✅ Conseguir prospectos, Ofrecer y Vender productos | — | — | — | `LeadOptions` |
| Áreas (`areas`) | Soporte, comercial, administrativo | — | — | ✅ | — | Áreas de Clientes |
| Identidad (`identity`) | De qué empresa es | — | — | ✅ | — | «Si no se sabe de qué empresa es» |
| Meta (`goal`) | Lleva a agendar o cotizar | — | — | ✅ | — | «¿Qué quieres que logre?» |
| Casos (`tickets`) | Levanta casos y dice cómo van | — | — | ✅ | — | Tipos de caso |
| Taller (`workshop`) | Equipo en taller, entrada, kilometraje, garantía | — | — | ✅ | — | Taller de Clientes |
| Saldo de póliza (`policy_balance`) | Horas o visitas que le quedan | — | — | ✅ | — | — (capacidad «Lo incluido») |
| Cobranza (`collections`) | Saldo, promesas, «ya pagué» | — | — | — | ✅ | Agente de Cobranza |

Funciones (quién prende cada una): `campaign_seller.rb`, `prospects.rb` (+ `prospect_units.rb`), `customers.rb`,
`collections.rb`, método `skills`. Registro de todas: `Motor2::Skills::ALL` (`app/services/motor2/skills.rb`).

**Revisiones del motor (aplican siempre, a todos)** — `Motor2::Runner`: montos que no vio (los que dijo el cliente con
palabras sí cuentan), ligas que no vio, instrucciones internas que se escapan, respuesta vacía, vueltas agotadas
(contesta sin herramientas).

## Ruta de un ajuste (de la pantalla a la IA)

Un ajuste nuevo de una habilidad pasa por estos lugares; si falta uno, no se guarda o no llega a la IA:

| # | Paso | Agentes listos | Campañas |
|---|---|---|---|
| 1 | La pieza de pantalla (compartida si la usan varios) | `views/readyAgents/*.vue` | la misma pieza, dentro de `views/campaigns2/` |
| 2 | La pantalla del agente la muestra y la manda | `ReadyAgentModal.vue`, `CustomersAgentModal.vue`, `CampaignSellerModal.vue`, `CollectionsAgentModal.vue` | `CampaignWizard.vue` y su pestaña |
| 3 | El servidor la deja pasar (lista blanca) | `ReadyAgentsController::SETTINGS` / `LISTS` | `TrackingCampaigns::CampaignAgent::SETTINGS` (o el `brief`: `Motor2Brief`) |
| 4 | La función la limpia y la guarda | `sanitize` de su función (`Prospects`, `Customers`…) | `CampaignSeller.sanitize` / `Motor2Brief` |
| 5 | La función se la pasa a la habilidad | método `skills` de la función | igual |
| 6 | Prueba de guardado | `spec/requests/api/v1/accounts/ready_agents_spec.rb` | `spec/services/tracking_campaigns/` |
| 7 | Dali y Constructor | guía en `config/assistant/guides/` y, si se configura, pieza del Constructor | igual |

Si la pieza de pantalla es compartida, el cambio se ve en todas las pantallas que la usan, pero cada una tiene que
pasar el ajuste (paso 2) y cada lista blanca dejarlo pasar (paso 3).

## Historial de cambios a habilidades

Tipo: **corrección** (algo que estaba mal: va a todos los que usan la habilidad) o **comportamiento** (hace algo
distinto: primero en el agente del reporte; se extiende después de probarlo en cada uno).

| Fecha | Habilidad | Cambio | Tipo | Aplica a |
|---|---|---|---|---|
| 2026-12-15 | Lista del servidor (Agentes listos) | Se guardan «Al calificar», mensajes finales y «de qué empresa es» | Corrección | Prospectos, Clientes |
| 2026-12-15 | Calificar | «Sigue atendiéndolo» no cierra ni vuelve a preguntar | Corrección | Prospectos |
| 2026-12-15 | Mensajes finales | Despedida una vez; renglones y listas al pegarla | Corrección | Prospectos (y Clientes los renglones) |
| 2026-12-15 | Inventario | Rango mínimo-máximo | Corrección | Prospectos |
| 2026-12-15 | Inventario | «Todo» hasta 20; catálogo o fotos primero de predefinidas | Comportamiento | Prospectos |
| 2026-12-15 | Buscar en fuentes | Hoja en modo Datos: sin corte a 1,500 y lista si solo contaba | Corrección | Todos |
| 2026-12-15 | Revisiones del motor | Monto dicho con palabras cuenta como visto; vueltas agotadas → respuesta sin herramientas | Corrección | Todos |
| 2026-12-15 | Citas | Si buscó horarios y no los escribió, el código los pone | Corrección | Todos los que agendan (Campañas, Prospectos, Clientes) |
| 2026-12-15 | Citas | No pregunta el día, ofrece los más próximos | Comportamiento | Campañas, Prospectos, Clientes |
| 2026-12-15 | Campaña | Cita sin calendario ni tipo → lo pasa a una persona | Corrección | Campañas |
| 2026-12-15 | Pasar a una persona | Sin plazo propio: avisa y escala solo el escalamiento de la bandeja; en pantalla, etiqueta «tiene / no tiene escalamiento» | Comportamiento (acordado para todos; nadie lo usaba) | Todos |
| 2026-12-17 | Plática guiada | Fotos sin foto en el inventario (o en general): primero el catálogo o liga de fotos de las predefinidas | Corrección | Fotos de una unidad: Prospectos (único con inventario). Fotos en general: todos los que buscan en fuentes (corregido 2026-12-18) |
| 2026-12-17 | Calificar | Faltan datos obligatorios: primero contesta lo que preguntó y al final pide los datos | Corrección | Prospectos |
| 2026-12-17 | Buscar en fuentes | Predefinidas: si con lo que buscó la IA no sale nada, otra vez con las palabras del cliente | Corrección | Todos |
| 2026-12-17 | Revisiones del motor | «Te comparto el catálogo» con su liga ya no cuenta como archivo prometido; la liga vista en los resultados (JSON) ya no se quita | Corrección | Todos (la de ligas también Agentes a medida) |
| 2026-12-17 | Horarios de Google | Un calendario público de Google (días festivos) que no se deja leer ya no deja sin horarios | Corrección | Todos los que agendan y la página de reservas |
| 2026-12-18 | Citas | Faltan datos obligatorios antes de los horarios: primero contesta lo que preguntó y al final pide los datos (como Calificar) | Corrección | Prospectos (único con datos obligatorios) |
| 2026-12-15 | Campaña (con cita) | «Después de agendar, ¿quién sigue la conversación?»: quien atiende la cita o persona/equipo; cuenta como pasarlo (asignada, esperando, nota) y la IA lo dice | Comportamiento | Campañas |
| 2026-12-15 | Campaña · Recordar | Aviso en día cerrado → día hábil anterior (nunca después del vencimiento) | Corrección | Recordar |
| 2026-12-15 | Campaña · Encuesta | «No quiero contestar» da de baja; una respuesta por mensaje; al terminar solo agradece; calificación solo en preguntas de calificación | Corrección | Encuesta |
| 2026-12-15 | Campaña | Recordar no recomienda ni cotiza del Catálogo; sin cita y «pasarlo» no habla de agendar; hora del evento con parte del día (Motor2::DayPeriod) | Corrección | Campañas |
| 2026-12-15 | Revisión «Pruébalo y lanza» | Con cita y sin nadie a quién pasar: aviso, no error (TrackingCampaigns::Motor2RelayCheck) | Corrección | Campañas |
| 2026-12-15 | Correos de campaña | Insertar imagen y adjuntar en Recordar y Encuesta; «Simular» llena {{oferta}} | Corrección | Recordar, Encuesta, todas |
| 2026-12-15 | Citas / Agenda avanzada | El «Recordatorio N h antes» del tipo de cita por fin se manda (Booking::Reminder); con tipo, el tipo decide si y cuándo y el agente o la campaña ponen el texto; con «pedir que confirme», un solo mensaje | Corrección | Todos los que agendan con tipo |
| 2026-12-15 | Campaña (con cita) | Todo el recordatorio en «Mensajes › Antes de su cita»; «El correo y si no contesta» | Comportamiento | Campañas |
| 2026-12-15 | Correos de campaña | Generar citas por correo: botones «Agendar mi cita» (página de reservas, cuenta como cita), «Tengo dudas» (a una persona) y «No me interesa» (por ahora no o baja) — TrackingCampaigns::EmailChoices; usa los resultados de siempre (booked, future_yes, unsubscribe) sin cambiarlos | Comportamiento | Generar citas por correo (nuevas: prendidos; de antes: apagados) |
| 2026-12-15 | Citas / Agenda avanzada | Liga de la videollamada en el tipo de cita (Meet por cita o liga fija; Booking::VideoLink): se pide al agendar y va en la confirmación del agente, la página de reservas, Dali y los recordatorios; si Google tarda, le llega después | Corrección | Todos los que agendan con tipo |
| 2026-12-15 | Citas (espejo en Google) | Meet solo en los tipos de videollamada; las citas sin tipo, como siempre; el espejo ya no crea dos eventos si corre dos veces | Comportamiento | Tipos de cita presenciales, por llamada o a domicilio |
| 2026-12-15 | Inscripción de campañas (descanso) | El descanso solo cuenta a quien de verdad se le mandó un mensaje y, de fábrica, solo campañas del mismo canal (TrackingCampaigns::Enroll.recent_sends) | Corrección | Todas las campañas |
| 2026-12-15 | Reglas de envío por bandeja | Descanso, horario hábil, tope por día y calentar se deciden en la bandeja (TrackingCampaigns::SendRules); las campañas nuevas nacen con ellas; Comunicar, Invitar y Recordar sin descanso | Comportamiento | Campañas nuevas |
| 2026-12-17 | Preguntas al interesado | Nueva: Conseguir prospectos (antes Generar citas) le hace sus preguntas al interesado, lo pasa o agenda y crea la oportunidad (`TrackingCampaigns::LeadOpportunity`); apagada en las campañas de antes | Comportamiento | Campañas (Conseguir prospectos) |
| 2026-12-18 | Preguntas al interesado | También en Ofrecer y Vender productos (kind offer), apagadas hasta que se prenden en «Cuando le interesa»; la oportunidad sale en Resultados | Comportamiento | Campañas (Ofrecer, Vender productos, Conseguir prospectos) |
| 2026-12-18 | Resultados de campaña | «Lo lograron» cuenta a los pasados a alguien y con cita también en Ofrecer, Vender productos y Reactivar (antes solo Conseguir prospectos) | Corrección | Campañas de interés |
| 2026-12-18 | Después de lograrlo (`Motor2::AfterGoal`) | Conseguir prospectos: después de agendar o de «Tengo dudas», si el cliente escribe la IA le contesta sus dudas sabiendo lo que ya pasó (sin ofrecer otra cita; si quiere cambiarla o pide a alguien, lo pasa) y el seguimiento vuelve a quedar como estaba | Comportamiento | Conseguir prospectos (falta Vender productos con cita) |
| 2026-12-18 | Persona atendiendo (`TrackingCampaigns::HandoffAttention.seller_owns?`) | Que una persona atendiera al contacto en una campaña pasada ya no calla a la campaña de hoy (solo cuenta lo atendido desde que empezó su seguimiento) | Corrección | Todas las campañas (motor 2.0) |
| 2026-12-18 | Correos de campaña | Cada correo de campaña sale con el asunto de su campaña aunque el contacto ya tuviera conversación de otra; cada recordatorio puede tener su asunto (también en Comunicar) | Corrección | Todas las campañas por correo |
| 2026-12-18 | Citas / Agenda avanzada | La página de reservas ya no toma la hora de una bandeja en UTC (con UTC, «martes a las 9» quedaba a las 3 de la mañana) | Corrección | Tipos de cita, campañas con cita |
| 2026-12-18 | Revisión «Pruébalo y lanza» | Con cita y la persona elegida queda en verde («Si pide hablar con una persona, lo pasa a …») | Corrección | Campañas con cita |
| 2026-12-22 | Unidades (búsqueda) | Sin el exacto suelta una palabra a la vez, la que más unidades comparten (el color), y se queda con la marca o el modelo; antes soltaba todas y daba las primeras del inventario | Corrección | Prospectos (único con inventario) |
| 2026-12-22 | Unidades | La misma búsqueda otra vez con unidades por dar sigue con las siguientes (como ver_mas_unidades); «ver todo» es todo el inventario | Corrección | Prospectos |
| 2026-12-22 | Unidades | ver_unidad no saca una unidad que el cliente no señaló ni nombró; «la primera» es de la última lista que le dio; no arrastra color o año de una búsqueda anterior | Corrección | Prospectos |
| 2026-12-22 | Qué sabe / Horario de la bandeja | Si nombra un día o pregunta el horario, el código busca el horario en las fuentes y gana sobre el de la bandeja (que es cuándo contesta el chat) | Corrección | Todos los que buscan en fuentes; horario de la bandeja: los 3 agentes listos |
| 2026-12-22 | Citas | La hora se pide una sola vez; si dice que pasa cuando pueda, no se insiste ni se agenda y se le dice que lo esperan en el horario del negocio | Corrección | Todos los que agendan (Prospectos, Clientes, campañas con cita) |
| 2026-12-22 | Revisión de archivos | «Te envié / te mandé el archivo» (en pasado) sin archivo en el turno también se corrige | Corrección | Todos |
