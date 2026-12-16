---
key: ia_detenida
title: Aviso rojo «Los agentes de IA y Dali están detenidos»
areas: []
keywords: [ia detenida, agentes detenidos, sin saldo, saldo openai, openai sin saldo, no hay saldo, se acabo el saldo, llave de openai, llave invalida, api key, el agente no contesta, los agentes no contestan, dali no contesta, dali no funciona, aviso rojo, recargar openai, billing, dali incluido, tope del dia, terminaron los dias, cortesia, ia de cortesia, 15 dias de cortesia, activar cortesia]
pages: [integrations]
sources: [app/services/kontrolya/ai_health.rb, app/services/motor2/ai_guard.rb, app/services/cases/ai/base_service.rb, app/javascript/dashboard/components/app/AiHealthBanner.vue, app/models/integrations/hook.rb]
reviewed: 2026-12-16
---
## Para qué sirve
- Avisarte en cuanto los agentes de IA (Agentes listos, campañas, Seguimiento IA) y Dali dejan de contestar porque **tu OpenAI conectado** dejó de servir (sin saldo o llave que ya no sirve), en vez de que solo dejen de responder.
- Conectar OpenAI no es obligatorio (desde el 15 de diciembre de 2026): si no lo conectas, o lo desconectas, no sale ningún aviso y Kontrolya funciona sin IA. Lo que usa IA (Dali, vectorizar, redactar) te dice ahí mismo que necesita OpenAI cuando lo abres.
- Si tu cuenta no ha usado su IA de cortesía, en los pasos de «Qué hacer» sale «Activar 16 días de IA de cortesía» (solo el Administrador): te lleva a Integraciones › OpenAI, donde con un clic tienes 16 días de IA de Kontrolya mientras arreglas tu cuenta de OpenAI. Solo se puede una vez por cuenta (ver [[dali]]).
- Sale como una franja roja arriba de Kontrolya, en todas las pantallas, con la causa, desde cuándo, cuántas conversaciones de clientes esperan respuesta y el botón «Qué hacer».

## Dónde está
- Arriba de cualquier pantalla, solo mientras hay un problema. El botón «Qué hacer» abre los pasos; el Administrador ve además «Recargar en OpenAI» o «Ir a Integraciones › OpenAI» ([[integrations]]).

## Las causas y qué hacer
- **Tu cuenta de OpenAI se quedó sin saldo:** entra a platform.openai.com con la cuenta dueña de la llave › Billing › agrega saldo o un método de pago (conviene la recarga automática). No hay que cambiar nada en Kontrolya.
- **La llave de OpenAI ya no sirve:** crea una llave nueva en OpenAI (API keys) y pégala en Ajustes › Integraciones › OpenAI.
- Sin OpenAI conectado, con Dali incluido (terminaron los días o se llegó al tope de hoy) o si falla la IA incluida de Kontrolya, **no sale la franja roja**. Los días de Dali incluido se avisan en Mi capacitación › Bienvenida ([[primeros_pasos]]); si le escribes a Dali, te dice por qué no puede contestar.
- Quien no es Administrador ve el aviso con «Avísale al Administrador» y que mientras conteste las conversaciones.

## Reglas y límites
- No revisa nada por su cuenta: el aviso lo prende una respuesta real de la IA que falla y lo quita la siguiente que sale bien. No carga la plataforma.
- Si no hay saldo o la llave está mal, los agentes dejan de intentar 10 minutos (no gastan llamadas que van a fallar) y luego prueban con el siguiente mensaje real. Por eso el aviso puede tardar hasta 10 minutos en quitarse después de recargar.
- Al guardar una llave nueva en Integraciones › OpenAI el aviso se quita de inmediato.
- Si OpenAI solo está saturado o caído un momento, no sale aviso: se reintenta solo.
- Al cliente final no se le manda ningún mensaje: su conversación queda esperando y la puede contestar una persona.

## Preguntas frecuentes
- ¿Por qué mis agentes no contestan? Si hay franja roja arriba, ahí dice la causa; si no, revisa que tengas OpenAI conectado en Integraciones (o días de Dali incluido) y que el agente esté prendido en su bandeja.
- Mi OpenAI se quedó sin saldo y no puedo recargar hoy, ¿qué hago? Si no has usado tu cortesía, en Integraciones › OpenAI activa «16 días de cortesía»: los agentes y Dali siguen con la IA de Kontrolya; cuando recargues, vuelve a guardar tu llave y se usa la tuya.
- No tengo OpenAI conectado y no sale ningún aviso, ¿está bien? Sí: conectarlo es opcional. Sin él los agentes de IA y Dali no contestan, pero el resto de Kontrolya funciona igual.
- Ya recargué y sigue el aviso: espera unos minutos; se quita con el siguiente mensaje que la IA conteste bien (a más tardar 10 minutos).
- ¿Dali también se detiene? Sí; además te dice la causa cuando le escribes.
