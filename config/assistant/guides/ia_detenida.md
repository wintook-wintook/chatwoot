---
key: ia_detenida
title: Aviso rojo «Los agentes de IA y Dali están detenidos»
areas: []
keywords: [ia detenida, agentes detenidos, sin saldo, saldo openai, openai sin saldo, no hay saldo, se acabo el saldo, llave de openai, llave invalida, api key, el agente no contesta, los agentes no contestan, dali no contesta, dali no funciona, aviso rojo, recargar openai, billing, dali incluido, tope del dia, terminaron los dias]
pages: [integrations]
sources: [app/services/kontrolya/ai_health.rb, app/services/motor2/ai_guard.rb, app/services/cases/ai/base_service.rb, app/javascript/dashboard/components/app/AiHealthBanner.vue, app/models/integrations/hook.rb]
reviewed: 2026-12-07
---
## Para qué sirve
- Avisarte en cuanto los agentes de IA (Agentes listos, campañas, Seguimiento IA) y Dali dejan de contestar por algo que tú tienes que arreglar, en vez de que solo dejen de responder.
- Sale como una franja roja arriba de Kontrolya, en todas las pantallas, con la causa, desde cuándo, cuántas conversaciones de clientes esperan respuesta y el botón «Qué hacer».

## Dónde está
- Arriba de cualquier pantalla, solo mientras hay un problema. El botón «Qué hacer» abre los pasos; el Administrador ve además «Recargar en OpenAI» o «Ir a Integraciones › OpenAI» ([[integrations]]).

## Las causas y qué hacer
- **Tu cuenta de OpenAI se quedó sin saldo:** entra a platform.openai.com con la cuenta dueña de la llave › Billing › agrega saldo o un método de pago (conviene la recarga automática). No hay que cambiar nada en Kontrolya.
- **La llave de OpenAI ya no sirve:** crea una llave nueva en OpenAI (API keys) y pégala en Ajustes › Integraciones › OpenAI.
- **No hay OpenAI conectado:** saca una llave en OpenAI y pégala en Ajustes › Integraciones › OpenAI.
- **Terminaron los días de Dali incluido:** conecta tu propia llave de OpenAI en Integraciones.
- **Se llegó al tope de hoy de Dali incluido:** mañana vuelve solo; con tu propia llave no hay tope.
- **La IA incluida de Kontrolya tiene una falla:** no es nada de tu cuenta; ya nos llega el aviso. Si no puedes esperar, conecta tu propia llave.
- Quien no es Administrador ve el aviso con «Avísale al Administrador» y que mientras conteste las conversaciones.

## Reglas y límites
- No revisa nada por su cuenta: el aviso lo prende una respuesta real de la IA que falla y lo quita la siguiente que sale bien. No carga la plataforma.
- Si no hay saldo o la llave está mal, los agentes dejan de intentar 10 minutos (no gastan llamadas que van a fallar) y luego prueban con el siguiente mensaje real. Por eso el aviso puede tardar hasta 10 minutos en quitarse después de recargar.
- Al guardar una llave nueva en Integraciones › OpenAI el aviso se quita de inmediato.
- Si OpenAI solo está saturado o caído un momento, no sale aviso: se reintenta solo.
- Al cliente final no se le manda ningún mensaje: su conversación queda esperando y la puede contestar una persona.

## Preguntas frecuentes
- ¿Por qué mis agentes no contestan? Si hay franja roja arriba, ahí dice la causa; si no, revisa que el agente esté prendido en su bandeja.
- Ya recargué y sigue el aviso: espera unos minutos; se quita con el siguiente mensaje que la IA conteste bien (a más tardar 10 minutos).
- ¿Dali también se detiene? Sí; además te dice la causa cuando le escribes.
