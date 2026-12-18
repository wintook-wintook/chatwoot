---
key: seguimiento_ia
title: Delegar seguimiento (Seguimiento IA)
areas: [conversations, sales, service, clients]
keywords: [catalogo de plantillas, plantillas de seguimiento, editar plantilla de seguimiento, como habla tu empresa, indicaciones mandan, distribuidora, prospecto de la distribuidora, seguimiento, contacto sin conversacion, crear conversacion, bandeja, seguimiento ia, delegar, delegar seguimiento, insistir, intentos, pausar seguimiento, reanudar seguimiento, cancelar seguimiento, objetivo, que el agente le escriba, ventana 24 horas, plantilla whatsapp, nota ia, respuestas predefinidas, seleccionar agente entrenado, agente entrenado, pide una persona, sin respuesta, dale seguimiento]
pages: [follow_up_presets, conversation, case, contact, trackings, canned_responses, ready_agents]
sources:
  - app/javascript/dashboard/views/gestorTickets/conversation/AiFollowUpModal.vue
  - app/javascript/dashboard/views/gestorTickets/conversation/AiFollowUpStatus.vue
  - app/javascript/dashboard/views/gestorTickets/conversation/followUpStarters.js
  - app/javascript/dashboard/routes/dashboard/contacts/components/ContactFollowUpAction.vue
  - app/javascript/dashboard/views/readyAgents/FollowUpPresets*.vue
  - app/controllers/api/v1/accounts/ai_follow_ups_controller.rb
  - app/controllers/api/v1/accounts/ai_follow_up_presets_controller.rb
  - app/models/ai_follow_up.rb
  - app/services/ai_follow_ups/*.rb
reviewed: 2026-12-18
---
## Para qué sirve
Seguimiento IA es un agente que le escribe al cliente por ti hasta lograr un objetivo concreto, por ejemplo «que confirme la cotización 1520 o saber por qué no». Insiste las veces que le digas, contesta las dudas del cliente y te avisa cómo terminó. Es uno de los agentes listos: sale como «Seguimiento» en Agentes IA › Agentes listos ([[ready_agents]]), y sus plantillas son los tipos de seguimiento que eliges al delegar.

## Dónde está
El botón «Delegar seguimiento» está en tres lugares:
- En la conversación, en el panel del contacto de la derecha.
- En el caso, en la pestaña Conversación (junto a «Programar mensaje»). Si el caso no tiene conversación, primero te pide ligar una.
- En la ficha del contacto. Ahí eliges en cuál de sus conversaciones trabaja el agente. Si todavía no tiene ninguna, eliges la bandeja (WhatsApp, SMS o correo) y al pulsar «Delegar» se abre la conversación ahí, asignada a ti.
- También desde el bloque «Agente IA» de la conversación (botón «Delegar seguimiento») y pidiéndoselo a Dali.
Delegar seguimiento es parte del módulo «Agentes de IA» (Ajustes › Tu empresa › Módulos, [[business_modules]]). Sin el módulo, el botón sale con un candado y al pulsarlo solo sale un aviso abajo de que el módulo no está activo; te quedas donde estás. Al Administrador le dice que se prende en Ajustes › Tu empresa › Módulos; a los demás, que lo consulten con su Administrador. Dali tampoco delega sin el módulo. Si se apaga el módulo, los seguimientos que estaban trabajando quedan «En pausa: módulo Agentes de IA apagado» (no le escriben al cliente y lo que conteste lo atiende una persona) y siguen solos en cuanto se vuelve a prender.
El botón se pone verde cuando hay un seguimiento trabajando. Para usarlo, la empresa necesita IA: su integración de OpenAI en Ajustes › Integraciones › OpenAI ([[openai_integration]]) o, en sus primeros días, Dali incluido.

## Cómo se hace
### Delegar un seguimiento
1. Pulsa «Delegar seguimiento».
2. Si quieres, en «Usar plantilla» elige una plantilla de seguimiento: llena los campos y los puedes ajustar. Si la cuenta aún no tiene, salen ejemplos para empezar (Cobranza amable, Seguimiento de cotización, Confirmar cita, Reactivar cliente).
3. En «¿Qué quieres lograr?» escribe el objetivo (es obligatorio).
4. En «Indicaciones para el agente» (opcional) dile el tono, qué ofrecer y qué no decir, como a un compañero.
5. En «Cuándo empezar» elige «Ahora» o «En una fecha».
6. En «Insistir hasta … veces sin respuesta · Cada …» pon cuántas veces (de 1 a 10) y cada cuántos minutos, horas o días.
7. En «Al terminar» elige «Avisarme» o «Avisarme y asignarme la conversación».
8. Si es WhatsApp, elige la plantilla para reabrir la ventana de 24 horas o deja «Que el agente elija la más conveniente».
9. Pulsa «Delegar».
También puedes pedírselo a Dali, por ejemplo «dale seguimiento a Mario para que mande la orden de compra»; te muestra una tarjeta y lo crea cuando confirmas.

### Si la conversación la atiende otro agente listo
- Si la conversación la atiende Atención a prospectos, Atención a clientes o Vendedor de campaña, la ventana te lo dice: «Esta conversación la atiende "X"…».
- Al pulsar «Delegar», ese agente se hace a un lado: deja de contestar y de mandar sus recordatorios mientras dura el seguimiento. Nunca le escriben los dos al cliente.
- Cuando el seguimiento termina (lo logró, no contestó, lo cancelaste…), el agente listo vuelve a atender la conversación; si el cliente escribe, él contesta.
- Si la atiende un agente a medida (los de antes), el seguimiento no arranca: primero pausa o cancela ese.

### Plantillas de seguimiento
1. En la ventana, después de llenar los campos, pulsa «Guardar como plantilla», ponle un nombre (por ejemplo «Cobranza amable 3 intentos») y «Guardar». Se guarda lo que quieres lograr, las indicaciones, los intentos, cada cuánto, qué hacer al terminar y la plantilla de WhatsApp; no la conversación ni la fecha.
2. Las plantillas son de toda la cuenta: cualquiera que delegue las usa. Quien la creó o un administrador puede actualizarla («Actualizar «nombre»» sale si la cargaste y le cambiaste algo) o borrarla (icono de basura junto a «Usar plantilla»).
3. Dali también las usa: «delega a Mario con Cobranza amable», o si lo que pides se parece a una, la usa y te lo dice en la tarjeta. Si ninguna encaja, arma el seguimiento con lo que dijiste y te ofrece guardarlo como plantilla.

### Cambiar un seguimiento que ya corre
1. Pulsa «Delegar seguimiento» otra vez: la ventana abre con lo del seguimiento que corre y un aviso de en qué intento va.
2. Cambia lo que necesites y pulsa «Reemplazar seguimiento»: se cancela el anterior y arranca este. Por omisión arranca cuando tocaba el siguiente intento, para no escribirle dos veces seguidas; puedes elegir «Ahora».
3. Con Dali: «al seguimiento de Mario ponle 5 intentos»; la tarjeta avisa que lo reemplaza.

### Ver cómo va, pausar, reanudar o cancelar
1. Debajo del botón aparece un renglón con el estado, los intentos (por ejemplo 1/3), el próximo contacto y la última plantilla usada. Pasa el mouse para ver el objetivo y el resultado.
2. Usa «Pausar», «Reanudar» o «Cancelar» en ese mismo renglón. Al cancelar, el agente deja de escribirle al cliente.
Estados posibles: trabajando, en pausa, cumplido, cerrado sin éxito, pide una persona, sin respuesta, no pudo escribir y cancelado.

## Dudas frecuentes
- El botón «Delegar seguimiento» tiene un candado, ¿por qué? Viene con el módulo «Agentes de IA», que tu cuenta no tiene prendido. El Administrador lo prende en Ajustes › Tu empresa › Módulos.
- ¿Por qué le habló a mi distribuidora como si fuera la clienta? Escribe en las indicaciones quién es la persona y de quién es lo que se sigue («es nuestra distribuidora; pregúntale cómo va SU prospecto»): las indicaciones mandan sobre el caso y la nota. Si te pasa con varios, ponlo una vez en Agentes IA › «Cómo habla tu empresa» ([[company_voice]]), en «Quién es quién».
- Sus mensajes salen con el «Formato de los mensajes» de «Cómo habla tu empresa» (emojis, firma, separación, negritas; si no lo llenaste, lo recomendado).
- Además de tus indicaciones, el agente toma lo general de «Cómo habla tu empresa» (incluidos los datos del negocio de la empresa), la nota «para IA» del contacto y las respuestas predefinidas.
- ¿Qué sabe el agente? Solo dos cosas: las respuestas predefinidas de la empresa (Catálogos › Respuestas Predefinidas) y la nota IA del contacto. El formulario te muestra esa nota y un enlace para editarla en la ficha. La nota IA es la nota del contacto marcada con «Marcar como nota para IA»; cada contacto tiene solo una. Si la empresa no tiene respuestas predefinidas, lo que no esté en la nota IA se lo pasa a una persona.
- ¿Y si la ventana de WhatsApp de 24 horas está cerrada? El agente manda una plantilla aprobada de esa bandeja y llena sus datos; cuenta como un intento. Solo sirven plantillas aprobadas sin archivo en el encabezado ni datos en los botones. Si no hay ninguna, se detiene con el estado «no pudo escribir».
- ¿Y si el contacto no tiene conversaciones? Desde su ficha elige «Bandeja por la que le escribe»: salen WhatsApp y SMS si tiene teléfono y correo si tiene correo. La conversación se crea solo al delegar (si cancelas, no se crea nada). En WhatsApp el primer mensaje siempre es una plantilla aprobada. Si no tiene teléfono ni correo, primero agrégalos.
- ¿Cómo me entero del resultado? Al terminar te deja una nota privada en la conversación con tu mención y, si hay caso, una nota en su actividad. Si el cliente pide una persona, te asigna la conversación.
- ¿Y si sale arriba la franja roja «Los agentes de IA y Dali están detenidos» (sin saldo en OpenAI, llave inválida, terminaron los días o el tope de Dali incluido)? El seguimiento no le escribe al cliente y lo vuelve a intentar cada 15 minutos; sigue en cuanto se arregla. Ver [[ia_detenida]].
- Si yo le escribo al cliente, el agente se pausa solo. Puedes reanudarlo después.
- Una conversación solo puede tener un seguimiento vivo a la vez, sea de Seguimiento IA o de un agente de siempre. Pausa o cancela el otro primero.
- ¿Dónde veo y edito las plantillas de seguimiento? En Catálogos › Comunicación › «Plantillas de seguimiento» ([[follow_up_presets]], Administrador): ahí las creas, editas o borras, y en «Ejemplos» pulsas «Agregar a mis plantillas» para copiar uno y ajustarlo. Lo que guardas con «Guardar como plantilla» en la ventana de delegar aparece ahí mismo.
- ¿Seguimiento IA o un agente a medida? Por omisión «Delegar seguimiento» abre el Seguimiento IA (el rápido: le dices qué quieres lograr). Si tu empresa tiene Agentes a medida, abajo aparece «Seleccionar agente entrenado», que abre la ventana «Gestión de Seguimientos» para usar uno de tus agentes entrenados (necesita además el Bot de Seguimientos activo en la bandeja). Los dos se quedan: el agente a medida es para cuando quieres control total de su entrenamiento.
- Si ya corre un seguimiento, el botón «Delegar seguimiento» abre ese: el de un agente a medida abre su ventana; el Seguimiento IA te lo muestra arriba del formulario (puedes cambiarlo por uno nuevo).
- Agentes IA › Seguimientos ([[trackings]]) lista los seguimientos de los agentes de siempre. Los de Seguimiento IA se ven en la conversación, el caso y la ficha del contacto.

## Quién puede
Cualquier usuario puede delegar en las conversaciones y casos que su rol le deja ver (todo o solo lo suyo). Agentes IA › Seguimientos lo ven quienes tienen el área Agentes IA (por omisión Administrador y Supervisor).
