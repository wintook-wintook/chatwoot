# Mejoras del agente de soporte (chat de Dali) — plan corto

Versión 1.1 · 23/12/2026 · rama `feat/mejoras_agente_soporte` (desde develop 0ca1a4999) · **D1 y D2 confirmadas · F1–F7 hechas**

Salió de leer las pláticas de `ayuda-dali` en dev (10 pláticas, 21 al 23/12/2026). Una sola rama, un commit por fase.

## Qué pasó

| Plática | Lo que escribió | Qué pasó | Fase |
|---|---|---|---|
| 4 | «si» | caso 698 «Centro de ayuda · «si»» | F1 |
| 4 | «y donde esta eso» | caso 699 con ese título, sin contexto | F1 |
| 7 | «como puedo contar un cuanta de correo» | no entendió «conectar» y pegó la guía de campañas | F1 |
| 1, 4 | «me puedes comunicar con un agente?», «quiero hablar con una persona» | «no es posible» / lo mandó al chat interno de su equipo | F2 |
| 49 | «me das la lista de agentes o usuarios» (5 intentos) | nunca la dio; culpó a su rol | F3 |
| 48 | «en que cuentas estoy configurado?» | «no tengo acceso» (el sistema sí lo sabe) | F3 |
| 49 | «kontrolya», al pedirle la empresa | preguntó la empresa en texto, sin botones, y luego lo mandó a «Nueva conversación» | F3 |
| 49 | canales de WhatsApp | ofreció «Revisa a fondo «Contacto mail»» y otras dos de correo | F4 |

Las pláticas 1 y 4 son del motor anterior (ChatAnswer). DaliAnswer ya lee la plática previa, pero F1 y F2 siguen
faltando: no tiene cómo pedir una aclaración ni un pase, y el caso se sigue titulando con el último mensaje tal cual.

## Qué se hace

- **F1 · Aclarar y casos con sentido.** Herramienta `pedir_aclaracion` (pregunta y hasta 3 opciones como botones): no
  cuenta como «no supo», así que no crea hueco ni caso. Un «sí» o «¿dónde está eso?» se entiende con lo anterior. Si aun
  así toca caso, un mensaje corto lleva en el título la última pregunta completa, y la descripción, los mensajes previos.
- **F2 · Pase a una persona.** Herramienta `hablar_con_persona`: Dali pregunta «¿Le paso esto al equipo de soporte?» con
  Sí / No. Con Sí se levanta el caso con la plática completa y dice que le escriben a su correo. Sin repetir caso en la
  misma plática y con el tope diario que ya existe.
- **F3 · Preguntas de su empresa.** Herramienta de solo lectura con sus empresas y su rol en cada una y, con la empresa
  elegida, sus usuarios (nombre, rol). «Agentes» puede ser usuarios o Agentes IA: si no es claro, F1 pregunta. La empresa
  siempre se pide con botones.
- **F4 · WhatsApp por Twilio.** `support_of_named_channel` busca «(WhatsApp)» y la de Twilio dice «(SMS / WhatsApp
  (Twilio))»: no coincide y caen todas las bandejas. Se compara por tipo, y sin coincidencias no se ofrecen otras.
- **F5 · Aviso por rol en el reintento con 👎.** `retry_and_save` usa ChatAnswer, que no pasa por GuideAccess.
- **F6 · Guías al día.** `assistant:guides:publish` no está en ningún script de despliegue del repo: tarea diaria que publica
  si algo cambió, para no depender de acordarse.

- **F7 · Diagnóstico de canal** (pedido el 23/12). «Mi canal no funciona», de cualquier tipo: si no dijo cuál, lo pregunta con
  botones (con más de 8 bandejas, primero el tipo); luego qué le pasa (no llegan, no salen, no contesta la IA, marca error,
  no sé) y lo revisa a fondo: qué funciona, qué no, por qué y qué hacer. Además de WhatsApp Cloud y correo, ahora se le
  pregunta en vivo a Telegram, Facebook, Instagram, TikTok y Twilio (`Support::Checks::ChannelLive`), también desde Dali en
  el panel.
- **F3 ampliada** (pedido el 23/12): `mi_cuenta` contesta cómo está configurado un canal, una conversación, una campaña, un
  Agente IA, sus equipos y etiquetas, con los permisos de quien pregunta (`Support::AccountFacts`).

## Confirmado

- **D1 · A quién le llega el pase (F2).** El portal no tiene widget y sus casos no tienen agente ni equipo asignado.
  Caso, no chat en vivo, asignado al equipo que se elija en la configuración del portal (`community.case.team_id`; ya
  tiene pantalla). Sin equipo elegido, el caso queda sin asignar.
- **D2 · Quién ve la lista de usuarios (F3).** Administradores, nombre y rol; a los demás, solo quiénes son sus
  administradores.

## Fuera de alcance

- Hay 7 artículos publicados el 23/12 en `ayuda-dali` que no son guías de Dali (157 a 163: discos SSD, conexiones lentas, casos de
  performance). El chat los usa: la 163 contestó «ventajas de un disco sólido». Se decide aparte si se quedan.

## Pruebas

Specs acotados por fase y las preguntas de la tabla, repetidas en el chat de dev con el modelo real.
