# frozen_string_literal: true

# Asistente (Dali) — agente de soporte (docs/agente_soporte_plan.md F8). Lo que hace vive en Assistant::SupportTools.
module Assistant::SupportToolDefinitions
  D = Assistant::ToolDefinitions

  KNOWN_SESSION = { type: 'integer',
                    description: 'Solo si lo trajo support_check en ESTA plática; si no lo sabes, omítelo (se usa la revisión abierta)' }.freeze

  ALL = [
    D.fn('support_check',
         'Revisa por qué algo del sistema no le funciona al usuario y trae la causa, qué hacer y dónde. checks (uno o ' \
         'varios): channel (bandejas: desconectada, correo que no lee el buzón, WhatsApp con Meta, último mensaje), message ' \
         '(mensajes que no salieron y por qué), ai_agent (por qué no contesta el agente IA; con conversation, por qué no hizo ' \
         'lo que debía: agendar, mandar un archivo, dar bien un dato, también en una plática del Probador; sin conversation, qué le ' \
         'falta al agente según sus 👎 y sus pruebas), campaign (campañas que no salen), ' \
         'permission (rol, áreas, acciones, bandejas y módulos: «no me deja», «no lo veo»), screen (los errores que le ' \
         'salieron en pantalla) y system (si es falla nuestra: colas ' \
         'atrasadas, reparto, errores del servidor) y automation (automatizaciones: apagada, condición inválida, qué acción ' \
         'falló; con conversation, si corrió ahí y cuál condición no se cumplió), knowledge (lo que sabe el agente: respuestas ' \
         'predefinidas sin vectorizar, Docs/Hojas que no sincronizan o no se leen, conexión al ERP con error) y files ' \
         '(espacio lleno, tipo o tamaño de archivo no permitido) y calendar (Google Calendar: conexión, tareas agendadas que ' \
         'no llegaron a Google y por qué, el calendario de un compañero) e import (qué filas de un Excel no entraron y por qué: ' \
         'contactos, cartera de cobranza, demo) y access (tus avisos por correo / push; con person, si un compañero aceptó su ' \
         'invitación y puede entrar) y module_rules (las reglas de un módulo contra un registro; rules_module=tickets: por qué el ' \
         'caso no se asignó o nadie avisó del vencimiento; portal: por qué un artículo no aparece en el Centro de ' \
         'ayuda; funnel con conversation: por qué no entró al embudo de Oportunidades o no pasó a la columna; ' \
         'calls (inbox opcional): por qué no entra o no suena una llamada de WhatsApp; surveys con conversation o ticket: ' \
         'por qué no se mandó la encuesta; collections con ' \
         'customer: por qué no se le cobró a un cliente o su saldo; prospecting con ' \
         'campaign o customer: correos de prospección que no salen o rebotan, la lista que subió; quotes con quote o ' \
         'customer: cotización que no se manda, no llega, sin PDF o que no deja editar; contracts con contract o customer: ' \
         'no avisó que vencía, no se renovó; client_portal con customer: el cliente no entra a su portal o no ve algo ahí; ' \
         'drive (file_name o customer): no se suben o no aparecen archivos del expediente; field con ticket o person: la ' \
         'visita no le llega o no le aparece al técnico, no deja terminar la orden) y ' \
         'conversation (con conversation: TODO lo que tocó esa conversación de una vez —sus ' \
         'mensajes, agente IA, campaña, automatizaciones, canal, cita y casos—; úsalo cuando señalen un error en una conversación) y ' \
         'scheduled (mensajes programados: no salió, no llegó, se quedó a medias; con conversation si la dijo) y visibility (por qué ' \
         'NO LE APARECE una conversación (conversation), un caso (ticket) o lo que trae un filtro guardado (view)) y ' \
         'general (cuando NINGUNA otra encaja: errores en su pantalla, fallas del sistema y qué cambió hace poco) y email_setup ' \
         '(quiere CONECTAR o configurar un correo: qué datos van según su proveedor; con email) e integration (webhooks, Slack, Dialogflow, ' \
         'traductor, OpenAI, sistema administrativo con el CRM: si están conectadas, si funcionan y desde cuándo fallan). ' \
         'Sin bandeja / campaña / automatización / ' \
         'conversación da un vistazo de todas. Trae ' \
         'session_id: pásalo en las siguientes llamadas del MISMO problema; y past_solutions: lo que a otras empresas les ' \
         'funcionó con lo mismo.',
         { checks: { type: 'array', items: { type: 'string', enum: Assistant::SupportTools::SUPPORT_CHECKS } },
           problem: { type: 'string', description: 'El problema con sus palabras (solo la primera vez)' },
           session_id: { type: 'integer', description: 'La revisión de este mismo problema, si ya hay' },
           inbox: { type: 'string', description: 'Bandeja: nombre o id. Si solo dijo el canal (WhatsApp, correo…), omítela: trae todas' },
           conversation: { type: 'integer', description: 'Número de la conversación (#123)' },
           message: { type: 'integer', description: 'conversation y ai_agent: el mensaje señalado (messageId de la liga), si viene' },
           campaign: { type: 'string', description: 'Campaña: nombre o id' },
           automation: { type: 'string', description: 'Automatización: nombre o id' },
           source: { type: 'string', description: 'knowledge: la fuente (Doc, hoja) o la conexión al ERP, por nombre' },
           email: { type: 'string', description: 'email_setup: el correo que quiere conectar (nunca la contraseña)' },
           integration: { type: 'string', description: 'integration: cuál, si la nombró (webhook, Slack…)' },
           meeting: { type: 'string', description: 'calendar: la tarea agendada (título o id)' },
           coworker: { type: 'string', description: 'calendar: el compañero cuyo calendario no ve (nombre)' },
           rules_module: { type: 'string', enum: Assistant::SupportMoreChecks::SUPPORT_MODULE_RULES.keys,
                           description: 'module_rules: el módulo' },
           ticket: { type: 'string', description: 'module_rules tickets / surveys / field, visibility: número o folio del caso u orden' },
           quote: { type: 'string', description: 'module_rules quotes: folio de la cotización (COT-0001)' },
           contract: { type: 'string', description: 'module_rules contracts: el concepto del contrato' },
           view: { type: 'string', description: 'visibility: el nombre del filtro guardado o carpeta' },
           customer: { type: 'string', description: 'collections: el cliente de la cartera; prospecting: el prospecto (nombre o correo); quotes, ' \
                                                    'contracts, client_portal, drive: el cliente' },
           article: { type: 'string', description: 'module_rules portal: título (o id) del artículo' },
           person: { type: 'string', description: 'access: el compañero que no puede entrar (nombre o correo); field: el técnico' },
           import_kind: { type: 'string', enum: %w[contacts receivables demo], description: 'import: qué importó, si lo dijo' },
           file_name: { type: 'string', description: 'files: el archivo que no sube (nombre.ext); drive: el que no aparece' },
           size_mb: { type: 'number', description: 'files: su tamaño en MB, si lo dijo' },
           place: { type: 'string', enum: %w[chat document field], description: 'files: conversación, expediente/portal o evidencia de campo' },
           channel: { type: 'string', enum: %w[whatsapp email sms], description: 'files: el canal, si era para mandarlo a un cliente' },
           contact_id: { type: 'integer', description: 'Contacto (solo si el usuario preguntó por un cliente)' },
           area: { type: 'string', enum: AccessRole::AREAS }, action: { type: 'string', enum: AccessRole::ACTIONS },
           module: { type: 'string', description: 'Módulo (clave de account_status)' },
           days: { type: 'integer', description: 'Días hacia atrás (7 si no lo dice; hasta 30)' } }, %w[checks]),
    D.fn('support_try_record',
         '«No puedo guardar el contacto / la organización»: prueba guardarlo con esos datos SIN guardarlo y dice qué lo ' \
         'impide (campo inválido, ya existe, permisos). kind: contact (name, email, phone_number, identifier) u organization ' \
         '(name, tax_id, key, legal_name). id: si era editar uno que ya existe.',
         { kind: { type: 'string', enum: %w[contact organization] }, fields: { type: 'object' }, id: { type: 'integer' },
           session_id: { type: 'integer' }, problem: { type: 'string' } }, %w[kind fields]),
    D.fn('support_close',
         'Cómo terminó el problema, cuando el usuario lo dice. outcome: worked (ya quedó: finding_code del hallazgo cuyo ' \
         '«qué hacer» siguió, o solution_id de la solución pasada que usó; si fue otra cosa, note con lo que hizo), ' \
         'not_worked (probó una solución pasada y no sirvió: solution_id; la revisión sigue abierta) o gave_up (ya no quiere seguir).',
         { session_id: KNOWN_SESSION, outcome: { type: 'string', enum: %w[worked not_worked gave_up] },
           finding_code: { type: 'string' }, solution_id: { type: 'integer' }, note: { type: 'string' } }, %w[outcome]),
    D.fn('support_offer_case',
         'Ofrece levantar un caso a soporte cuando la revisión no encontró la causa, lo que sugeriste no funcionó o el usuario ' \
         'pide hablar con alguien. Trae los botones para que conteste; pregunta «¿Levanto un caso a soporte con lo que revisamos?».',
         { session_id: KNOWN_SESSION }),
    D.fn('support_escalate',
         'Levanta el caso a soporte con todo lo revisado. SOLO después de que el usuario dijo que sí (al botón o con sus ' \
         'palabras). note: lo que agregó el usuario, si dijo algo más.',
         { session_id: KNOWN_SESSION, note: { type: 'string' } })
  ].freeze
end
