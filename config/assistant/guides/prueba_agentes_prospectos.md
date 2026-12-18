---
key: prueba_agentes_prospectos
title: Compartir la prueba de un agente con un prospecto (liga de prueba)
areas: [ai_agents]
keywords: [compartir prueba, liga de prueba, link de prueba, liga del agente, que el prospecto pruebe, que el cliente pruebe, demo del agente, demostracion del agente, probar sin whatsapp, sin telegram, sin canal, mandar prueba, qr del agente, codigo qr, vigencia, dias de vigencia, alargar liga, apagar liga, pruebas de agentes, bandeja pruebas de agentes, visitante de la demo, contestar en vivo, tomar la platica, el agente se calla, limite de mensajes, la demostracion termino, cita simulada]
pages: [ready_agents, ai_agents, conversations]
sources:
  - app/services/agent_demos/*.rb
  - app/controllers/public/agent_demos_controller.rb
  - app/controllers/api/v1/accounts/agent_demo_links_controller.rb
  - app/views/public/agent_demos/*.erb
  - app/javascript/dashboard/components/agentDemos/*.vue
reviewed: 2026-12-18
---
## Para qué sirve
Para que un prospecto vea cómo atiende tu agente de IA sin conectar WhatsApp ni Telegram. Le mandas una liga, la abre en su celular o computadora y platica con el agente como si fuera un cliente. El agente contesta igual que en el canal real: su conocimiento, sus respuestas predefinidas, sus fotos y archivos, cómo califica y su cierre.

Sirve para vender Kontrolya o para que un distribuidor enseñe sus demos (mejor desde una cuenta alterna, ver [[cuentas_alternas]]).

## Dónde está
- En el probador de cada agente: Agentes IA › Agentes listos ([[ready_agents]]), al abrir el agente, botón «Compartir prueba» arriba del chat de prueba.
- En la ficha de un agente 2.0, arriba del probador.
- Solo para agentes del Motor 2.0 ya guardados, y solo para el Administrador.

## Crear una liga
1. Pulsa «Compartir prueba».
2. Escribe para quién es (opcional, por ejemplo «Demo para Taller Pérez»).
3. Escribe los **días de vigencia** (de 1 a 365) y cuántos mensajes puede mandar en cada plática (40 por omisión).
4. Pulsa «Crear liga». La liga se copia sola.

Por cada liga puedes:
- «Copiar liga»;
- «Mandar por WhatsApp» (abre WhatsApp con el texto listo);
- «Código QR» (para enseñarlo en una reunión o imprimirlo);
- «Alargar»: escribe los días nuevos, contados desde hoy;
- «Apagar» o «Prender».

Cada liga dice cuándo vence, cuántas veces se abrió y cuántas pláticas tuvo.

También se la puedes pedir a Dali: «Dame una liga de prueba del agente de prospectos por 7 días».

## Qué ve el prospecto
- Una página con el logo de tu empresa, el nombre del agente, la marca «Demostración» y un chat.
- Arriba, un campo opcional «Déjanos tu nombre y WhatsApp para que te contactemos».
- **Las citas se simulan:** el agente ofrece horarios y «agenda», pero no se crea la cita real, ni el evento en Google, ni la oportunidad. La página lo dice.
- Si vuelve a abrir la liga en el mismo celular, sigue la misma plática.

## Las pláticas en Conversaciones
- Cada plática se guarda en Conversaciones, en la bandeja «Pruebas de agentes» (se crea sola con la primera liga y no manda nada a ningún lado). Lleva la etiqueta «prueba-de-agente».
- El contacto sale como «Visitante de la demo · {liga}» hasta que deja su nombre y WhatsApp; entonces toma sus datos y queda una nota con ellos.
- La conversación se le asigna a quien creó la liga: le llega el aviso cuando un prospecto empieza a platicar.
- **Contestar en vivo:** si escribes en esa conversación, el agente se calla y tu mensaje le sale al prospecto en la página (con tu nombre) mientras la tenga abierta, o la siguiente vez que la abra. Tu mensaje no se manda por WhatsApp.

## Topes
- Mensajes por plática: los que pusiste (40 por omisión). Al llegar, la página le pide sus datos.
- Por liga: 30 pláticas al día.
- Por celular o conexión: 3 pláticas al día en la misma liga.
- La IA es la de tu cuenta, con sus topes (en una cuenta alterna, los de la alterna).
- Al vencer o apagarla: «Esta demostración terminó».

## Preguntas frecuentes
- **No veo «Compartir prueba».** Guarda primero el agente; solo lo ve el Administrador y solo en agentes 2.0.
- **¿Puedo cambiar los días después?** Sí: escribe los días en «Alargar»; cuentan desde hoy.
- **El prospecto dice que el agente no contesta.** Revisa que tu cuenta tenga IA (Ajustes › Integraciones › OpenAI) y que no hayas tomado tú la plática.
- **¿Se agenda la cita de verdad?** No, en la prueba se simula. Si le interesa, agéndala tú desde su conversación.
