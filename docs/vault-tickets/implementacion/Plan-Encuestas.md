# Plan — Encuestas y opinión de clientes (módulo «Encuestas»)

**Origen (2026-12-07):** las encuestas estaban regadas: la campaña de encuesta (respuestas dentro de cada seguimiento),
la calificación al cerrar un caso (un dato suelto) y el CSAT de Chatwoot. El usuario pidió «un módulo completo de
encuestas conectado a todo Kontrolya, que el usuario nunca quiera dejar de usar». Decisiones: **solo clientes** (no RH);
**módulo que se vende aparte**, con la calificación al cerrar casos de base como hoy; «hazlo todo sin parar».

**Investigación:** HubSpot (encuesta al cerrar un ticket, una por ticket, NPS periódico en el contacto), Zoho (respuestas
en la ficha y automatizaciones, kiosco sin internet), Qualtrics/Delighted/CustomerGauge (cerrar el ciclo con los
detractores en < 48 h; 3× promotores), SurveyMonkey (temas y tono con IA), SurveySparrow (reglas contra el cansancio),
WhatsApp (proveedores reportan 30–50 % de respuesta contra 2–15 % por correo).

## Hecho (rama `7dic`)
- **Datos** (migración `20261211100000`): `surveys` (preguntas, ajustes, liga general), `survey_triggers` (cuándo se
  manda), `survey_invitations` (la liga de cada cliente y su estado) y `survey_responses` (un solo registro: de dónde
  salió, canal, respuestas, NPS / satisfacción / facilidad, banda, baja, comentario, tono y temas, a quién califica, caso
  de recuperación, `legacy_key` para lo de antes). El módulo nace apagado en las cuentas que guardan sus módulos.
- **Preguntas** (`Surveys::Questions`): nps, rating (caritas), ces, sí/no, opción, abierta, «¿quién te atendió?»;
  desde cuánto es baja y «solo si la anterior salió baja».
- **Plantillas** (`Surveys::Presets`): NPS, satisfacción del servicio, entrega en taller, visita, después de la compra,
  después del evento, antes de renovar, entrevista de diagnóstico.
- **Disparadores** (`Surveys::Triggers`): caso resuelto o cerrado (taller al entregar), caso llega a una etapa, visita
  reportada, evento cerrado (a quien asistió), contrato por vencer (`Surveys::DailyJob`), conversación resuelta
  (`SurveyListener`). Con espera. La calificación de siempre no sale si una encuesta ya cubre ese caso.
- **Envío** (`Surveys::Sender` / `Delivery`): WhatsApp con la ventana de 24 h, si no correo (`SurveyMailer`), si no
  queda «Por contestar» para copiar la liga.
- **Contra el cansancio** (`Surveys::Throttle`): máximo por periodo (2 en 30), una por origen, NPS cada N días y no a
  quien tiene un caso abierto.
- **Cerrar el ciclo** (`Surveys::FollowUp`): baja → caso de recuperación (tipo, para quién, plazo) y nota en el caso;
  promotor → reseña (liga de Google) y referido (`/opinion/r/:token`: entra como prospecto con el responsable).
- **Páginas públicas** (`Public::SurveysController`): `/opinion/:token`, liga general y QR `/opinion/e/:public_token`
  (busca o da de alta al cliente por teléfono o correo) y referidos.
- **Pantallas:** Catálogos › Encuestas (preguntas, cuándo se manda, qué pasa después, liga y QR, reglas); Clientes ›
  Opinión de clientes (NPS, satisfacción, facilidad, tasa de respuesta, 6 meses, por persona, por encuesta, temas con IA,
  recuperación, comentarios); bloque «Opinión» en la ficha del cliente, la organización y el caso (mandar o llenar).
- **Conectado:** lo de antes se copia (`Surveys::Mirror`: calificación al cerrar casos y campañas de encuesta); la
  campaña toma preguntas del catálogo; los agentes del Motor 2.0 saben la última opinión (`Surveys::AgentNote`, solo
  con el módulo); Dali `survey_summary`; pieza «surveys» del Constructor; guías de Dali.

## Pendiente
- Plantillas de WhatsApp para mandar fuera de las 24 h (hoy: correo o a mano).
- Encuesta conversacional con el agente al final de su plática (hoy la hace la campaña).
- Kiosco sin internet; Mi resumen con la tarjeta de NPS; salud de la organización con tendencia.
- Probar con WhatsApp y correo reales; medir el costo de los temas con IA.
