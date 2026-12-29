# Dali: que acierte en su primera respuesta

> v1.0 · 29/12/2026 · rama `feat/dali_primera_respuesta`. Solo soporte y las reglas de Dali: **no toca los motores de agentes ni cómo se guardan**.

## De dónde sale

Se corrieron 10 quejas típicas, sin número de conversación, con Dali y el investigador reales en la base de pruebas.
El investigador acertó en las 8 que revisó. Dali, en su primera respuesta: 3 bien, 1 a medias y 6 mal.

```
antes   «mi agente no…» ──► ¿quién atiende cada bandeja? ──► «todo está bien» ──► se levantaba un caso
ahora   «mi agente no…» ──► ¿cómo está armado? ─┬─ hay causa ──► la dice, con qué hacer
                                                └─ no la hay ──► pide el número de una conversación
```

## Los 6 puntos

| # | Qué pasaba | Qué se hizo | Dónde |
|---|---|---|---|
| P1 | Sin número de conversación, concluía sin ver el agente | Revisa cómo está armado: acciones mal escritas, copias anteriores, fuentes y archivos que ya no tiene. Si no hay causa, pide una conversación | `Support::Checks::AgentSetup`, `TurnReview::Unpointed` |
| P2 | Daba causas sin comprobarlas | Primero ve si la persona está en la bandeja y luego su rol · «No encontré la causa» en vez de suponer · `{{archivo}}` escrito es falla nuestra si el archivo está subido y bien escrito | `Checks::Permissions`, `Checks::Conversation`, `TurnReview::LiteralFile` |
| P3 | Lo automático (G4) no arrancaba si la falla era nuestra | Sí arranca; también con el caso de un error del servidor | `AutoInvestigation`, `Escalation#automatic!` |
| P4 | Dos casos de la misma falla | Si el caso ya es «Falla nuestra», se le anota la línea | `CodeFault` |
| P5 | No decía por qué se pausó la campaña | Si solo una campaña falla, trae su motivo y qué hacer | `Checks::Campaigns` |
| P6 | Pedía corregir algo ya corregido | Dice qué decía la ficha 2.0 ese día y qué dice hoy | `TurnReview::LaterChange` |

## Reglas

- «Causa» solo si se sabe de qué agente habla (es el único o lo nombró) y lo mal armado es de lo que se queja. Con varios agentes, es sospecha.
- Lo que dicen las instrucciones solo se le enseña a quien entra a Agentes IA. Nunca se nombran bandejas que la persona no ve.
- G4 sigue **apagada** de fábrica.

## Resultado (29/12/2026, mismas 10 quejas, US$0.93)

- Dali: de 3 a 10 bien. En 7 dio la causa con el primer mensaje; en 3 (horario ya corregido, foto, `{{lista_precios}}`) primero pidió la conversación.
- Las 3 de código se investigaron solas y el veredicto fue correcto. La de la pantalla de Rutas quedó en un solo caso.
- `{{lista_precios}}` salió bien en la segunda vuelta: el caso de prueba creaba el archivo después de la respuesta.
- Pruebas de soporte, asistente y Centro de ayuda: 711 de 712; la que falló (`agenda_tools_spec.rb:23`) usa nombres al azar y pasó 3 de 3 al repetirla.

## Límites

- Son 10 casos hechos a mano y las correcciones salieron de ellos: el resultado no es un porcentaje para casos nuevos.
- Que la ficha haya cambiado después es una sospecha: Dali compara, y pide probar en una conversación nueva.
- Sin verificar en el navegador.
