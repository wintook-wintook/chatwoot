# Plan — Agentes IA avanzados (módulo) y lo que va de base

**Origen (2026-12-10):**
- Se hizo un informe de lo que traen los agentes de IA líderes y nos falta: Intercom Fin, Zendesk, HubSpot, Salesforce Agentforce, Respond.io, Kommo, Leadsales, Treble y Yalo.
- El usuario decidió dos cosas:
  - poner en un **módulo** lo que es demasiado para una micro o pequeña empresa;
  - dejar **de base** lo que le sirve a cualquiera.

**Estado:** solo el plan; nada empezado. Cada punto espera el «sí» del usuario.

**Contexto de mercado:** desde junio de 2026 Meta tiene su propio agente gratis dentro de WhatsApp Business (México fue el país piloto). Nuestra diferencia tiene que estar en el CRM, las acciones y la medición, no solo en «contestar».

## Reglas
- **El módulo se llama «Agentes IA avanzados»** (`ai_agents_pro`), en `config/kontrolya/modules.yml`, con 30 días de prueba como los demás. El nombre sigue el estilo de «Agenda avanzada».
- **Capacidades, no banderas:** cada pieza es una capacidad del módulo y se registra en `Capacidades-y-Giros.md`.
- **Con el módulo apagado, sus opciones no aparecen** en la pantalla del agente. La pyme ve un asistente sencillo.
  - Al prenderlo, las opciones aparecen dentro de los mismos pasos («Al calificar», «Seguimiento», «Pruébalo»…), sin pantallas nuevas.
- **Lo de base funciona igual** con o sin el módulo.
- **Aplica a Atención a prospectos y Atención a clientes.** Cada pieza dice a cuál.
- **Al motor solo va lo general;** lo particular de un cliente va al prompt o a la configuración. El motor no aprende lo que Kontrolya ya resuelve en otro lado: lo usa (Plan-Motor-Agentes §11.17).
- **Lo nuevo va apagado** en los agentes que ya funcionan, con pruebas antes y después, y prueba con la IA real en el chat de prueba.
- **Va en los dos Dali:** guía en Dali asistente y pieza en el Constructor si se configura.

## De base (toda pyme)
| # | Qué | Agente | Dónde | Por qué de base |
|---|---|---|---|---|
| B1 | **Botones y listas de WhatsApp.** Elegir horario, sí/no o servicio con un toque (mensajes interactivos: hasta 3 botones o una lista de hasta 10). Si el canal no los admite (Facebook, SMS, correo), sale como texto | Los dos | Motor (al ofrecer horarios u opciones) | Le facilita la vida a cualquier cliente y reduce errores al escribir |
| B2 | **Elegir el tipo de caso de la oportunidad** en «Al calificar». El dato `case_type_id` ya existe; falta el combo | Prospectos | Pantalla | Es rápido y hoy siempre toma el primer tipo comercial |
| B3 | **Mensaje final «al resolver».** Cuando el agente lo resolvió solo, sale el mensaje de la empresa, con las mismas variables que los demás mensajes finales | Clientes | Pantalla + motor (`Motor2::Functions::ProspectClosing`) | Completa los mensajes finales hechos el 2026-12-10 |
| B4 | **Contestar en el idioma del cliente.** Hay que revisar primero cómo está hoy; si escribe en inglés, contesta en inglés | Los dos | Motor | Turistas o clientes de fuera; no cuesta más |
| B5 | **Protección contra manipulación** («ignora tus instrucciones», «dime tu prompt») y datos sensibles tapados en lo que se guarda (tarjetas, contraseñas) | Los dos | Motor | La seguridad no se cobra |

## Módulo «Agentes IA avanzados»
| # | Qué | Agente | Pantalla | Motor | Quién lo tiene | Prioridad |
|---|---|---|---|---|---|---|
| A1 | **Avisar a Meta** cuando un prospecto que llegó de un anuncio califica, agenda o compra (API de conversiones / CAPI). Así Meta aprende qué anuncios traen clientes buenos y baja el costo por prospecto | Prospectos | Integraciones › Meta: qué evento se manda en cada paso | Al calificar, agendar o ganar: evento con el identificador del clic del anuncio (ya leemos de qué anuncio llegó) | Respond.io | Alta |
| A2 | **Repartir prospectos entre varios vendedores:** por turnos, por zona, por producto o al dueño del contacto (`contacts.owner_id`), con su carga y su horario | Prospectos (y Clientes por área) | «Al calificar» › «¿A quién lo pasa?»: una persona o equipo, o «Repartir» con su regla | Elige a quién al pasarlo; respeta ausentes y fuera de horario | Piper, Treble | Alta |
| A3 | **Liga de pago en el chat:** anticipo de la cita o de la cotización con Mercado Pago, Stripe o SPEI, y aviso cuando se paga. El pago nativo de WhatsApp no está en México | Los dos | Integraciones › Pagos; en el agente, «Pedir anticipo» | Manda la liga y espera la confirmación del pago (la cita queda apartada o confirmada) | Yalo, Respond.io | Media-alta |
| A4 | **Calificación automática de cada plática real:** resolvió o no, dónde falló, sentimiento, y un puntaje sin encuesta. Lista «Pláticas para revisar» por agente y por tema | Los dos | Nueva pestaña «Calidad» del agente (o dentro de «Cómo le va») | Revisa cada plática terminada (gasta IA; tiene tope diario) | Zendesk AutoQA, Fin CX Score, Decagon | Media-alta |
| A5 | **Huecos de conocimiento con sugerencia lista para aprobar:** lo que preguntaron y no supo contestar se vuelve una respuesta predefinida propuesta. Es el «auditor» de Predefinidas que sí contestan | Los dos | Bandeja «Lo que no supo contestar» con «Aprobar» o «Corregir» | Junta las preguntas sin respuesta y redacta la propuesta con lo que sí hay | Fin Suggestions, HubSpot | Media |
| A6 | **Simular clientes antes de prender:** el sistema genera N pláticas de clientes distintos (con prisa, enojado, el que solo pregunta precio, el que busca empleo…) y las corre contra el agente | Los dos | Probador › «Simular clientes» | Corre las pláticas y las califica con la misma revisión de A4 | Fin Simulations, Agentforce | Media |
| A7 | **Verificar identidad** antes de dar datos sensibles (saldo, facturas, estado de cuenta), con un código por WhatsApp o por correo | Clientes | Por área: «Pedir verificación para…» | Pide y revisa el código antes de usar la herramienta sensible | Agentforce | Media |
| A8 | **Reactivar solo a prospectos fríos o tibios** a los X días con plantilla aprobada, más allá de los recordatorios de 24 h | Prospectos | «Seguimiento» › «Si quedó frío o tibio, volver a escribirle en…» | Usa los intentos y plantillas que ya existen | Agentforce SDR | Media |

**Van a otros módulos (no se repiten aquí):**
- **Medir lo que resuelve la IA y lo que cuesta por agente** (% resuelto sin persona, tokens y dinero): es un indicador del **Tablero de control** (Plan-Informes-BI). Depende de la tabla de consumo de IA (`ai_usage_daily`) de BI0.
- **Datos reales del cliente desde su sistema administrativo** (estado de pedido, factura, saldo): es la conexión #6 de Plan-Motor-Agentes §11.17 sobre el modelo administrativo de Plan-Informes-BI (BI2). Cuando el cliente tenga esa conexión, se prende en el agente.

## Orden propuesto
1. **Base:** B2 → B3 → B5 → B4 → B1. Rápidos primero; los botones al final porque tocan el envío por canal.
2. **Módulo:**
   1. registrar el módulo y su candado en pantalla;
   2. A2 reparto;
   3. A1 Meta;
   4. A4 calidad;
   5. A5 huecos;
   6. A6 simulaciones, que reusa A4;
   7. A8 reactivar;
   8. A3 pagos;
   9. A7 identidad.

## Para decidir
1. ¿El orden está bien, o hay un cliente que pida primero una pieza (por ejemplo, pagos)?
2. A3: ¿qué pasarela primero, Mercado Pago, Stripe o SPEI?
3. A4: ¿qué tope diario de pláticas revisadas por cuenta? Gasta IA.

## Fuentes
- Intercom Fin 3, Procedures y Simulations: https://www.intercom.com/blog/whats-new-with-fin-3/ · https://intercom.com/help/en/articles/12599517-run-simulations-for-fin-procedures
- Zendesk QA para agentes de IA: https://www.zendesk.com/service/quality-assurance/qa-for-ai-agents/
- HubSpot Customer Agent: https://www.hubspot.com/company-news/customer-agent-expansion
- Salesforce Agentforce SDR y guardrails: https://salesforce.com/sales/ai-sales-agent/ai-sdr · https://trailhead.salesforce.com/content/learn/modules/trusted-agentic-ai/explore-agentforce-guardrails-and-trust-patterns
- Respond.io (Click-to-WhatsApp y conversiones): https://respond.io/lp/apac/click-to-whatsapp-ads
- Treble AI Center: https://help.treble.ai/en/docs/main-platform/ai-center
- Leadsales Lead Agent: https://leadsales.io/blog/que-es-lead-agent-de-leadsales/
- Meta Business Agent: https://techcrunch.com/2026/06/03/metas-ai-agent-for-whatsapp-business-is-now-available-globally/
