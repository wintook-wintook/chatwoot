# frozen_string_literal: true

# Plan-Constructor-CRM K2 — las herramientas de Dali en modo Constructor (formato de OpenAI). Solo editan el plano.
module CrmBuilder::Tools # rubocop:disable Metrics/ModuleLength -- la definición de la herramienta (2026-12-18: + survey_forms)
  STR = { type: 'string' }.freeze
  LIST = { type: 'array', items: STR }.freeze

  def self.fn(name, description, properties, required = [])
    { type: 'function', function: { name: name, description: description,
                                    parameters: { type: 'object', properties: properties, required: required } } }
  end

  PLAN = {
    business: { type: 'object', description: 'Lo que contó de su empresa',
                properties: { what: STR, sells: STR, clients: STR, how_arrive: { type: 'string', description: 'Cómo le llegan los clientes' } } },
    modules: { type: 'object', description: 'Módulos a prender (true) o apagar (false)',
               properties: Kontrolya::Modules.keys.index_with { { type: 'boolean' } } },
    case_types: { type: 'array', description: 'Lista completa de sus formas de trabajar (reemplaza la anterior)',
                  items: { type: 'object', required: %w[name case_class stages],
                           properties: { name: STR, case_class: { type: 'string', enum: CrmBuilder::Plan::CASE_CLASSES },
                                         stages: { type: 'array', items: STR, description: '3 a 6 etapas abiertas, en orden' } } } },
    reasons: { type: 'object', properties: { won: LIST, lost: LIST } },
    task_outcomes: LIST,
    unit_types: { type: 'array', items: { type: 'string', enum: UnitSales::Presets.all.pluck('preset') } },
    equipment_types: { type: 'array', items: { type: 'string', enum: Workshop::Presets.all.pluck('preset') } },
    workshop_setup: { type: 'boolean', description: 'true = activar el taller cuando su módulo YA está prendido pero workshop.active es ' \
                                                    'false (al prender el módulo se activa solo)' },
    surveys: { type: 'array', description: 'Encuestas para sus clientes (plantillas; prende el módulo Encuestas)',
               items: { type: 'string', enum: Surveys::Presets.all.pluck('preset') } },
    survey_forms: CrmBuilder::SurveyForms::SCHEMA, # encuestas con sus preguntas (2026-12-18)
    appointment_types: { type: 'array', description: 'Tipos de cita (lista completa): con qué servicios de su catálogo y quién ' \
                                                     'atiende, por nombre; public = página de reservas (prende Agenda avanzada)',
                         items: { type: 'object', required: %w[name],
                                  properties: { name: STR, minutes: { type: 'integer' },
                                                modality: { type: 'string', enum: AppointmentType::MODALITIES },
                                                services: LIST, hosts: LIST, customer_chooses: { type: 'boolean' },
                                                public: { type: 'boolean' } } } },
    agents: { type: 'array',
              items: { type: 'object', required: %w[kind],
                       properties: { kind: { type: 'string', enum: CrmBuilder::Plan::AGENT_KINDS }, name: STR,
                                     objective: { type: 'string', enum: Motor2::Functions::Prospects::OBJECTIVES.keys },
                                     qualify_actions: { type: 'array', items: { type: 'string', enum: Motor2::Functions::Prospects::ACTIONS },
                                                        description: 'Prospectos: qué hace al calificar (se pueden juntar)' },
                                     qualify_handoff: { type: 'boolean', description: 'Prospectos: al calificar o agendar, ¿lo pasa?' },
                                     price_source: { type: 'string', enum: CrmBuilder::Plan::PRICE_SOURCES },
                                     appointment_type: { type: 'string', description: 'Nombre del tipo de cita con que agenda' },
                                     appointment_offer: { type: 'string', enum: Booking::AgentSettings::OFFERS,
                                                          description: 'slots horarios en el chat, link la liga de reservas, both ambas' } } } },
    working_hours: { type: 'object', properties: { days: { type: 'array', items: { type: 'integer' }, description: '1 = lunes … 7 = domingo' },
                                                   open: { type: 'string', description: 'HH:MM' },
                                                   close: { type: 'string', description: 'HH:MM' } } },
    escalation: { type: 'object', description: 'Escalamiento si el cliente lo quiere: cuando nadie contesta, aviso al responsable ' \
                                               'y luego se escala a quien construye',
                  properties: { level1_minutes: { type: 'integer', description: 'Minutos sin respuesta para avisar (15)' },
                                level2_minutes: { type: 'integer', description: 'Minutos para escalar (45)' } } },
    company_tone: { type: 'string', enum: AgentBase::CompanyVoice::TONES.keys,
                    description: 'Cómo le hablan a sus clientes: cercano (de tú), formal (de usted) o directo (de tú). ' \
                                 'Lo toman todos sus agentes de IA' },
    format_notes: { type: 'string', description: 'Cómo quiere que se vean los mensajes de sus agentes de IA, con sus palabras ' \
                                                 '(solo si lo dijo: «separados y claros», «sin emojis»…)' },
    # 2026-12-09: las piezas de catálogo (CrmBuilder::ExtraPieces) y el ejemplo.
    products: { type: 'array', description: 'Sus productos y servicios principales (lista completa; 3 a 10). Precio solo si ' \
                                            'lo dijo (si no, 0)',
                items: { type: 'object', required: %w[name],
                         properties: { name: STR, kind: { type: 'string', enum: %w[product service] }, price: { type: 'number' },
                                       minutes: { type: 'integer', description: 'Lo que dura un servicio, si lo dijo' } } } },
    canned_responses: { type: 'array', description: 'Preguntas frecuentes de sus clientes con su respuesta (las usan los agentes y Dali)',
                        items: { type: 'object', required: %w[question answer], properties: { question: STR, answer: STR } } },
    labels: { type: 'array', items: STR, description: 'Etiquetas para conversaciones y contactos (una palabra o con guiones: cliente-vip)' },
    contract_types: { type: 'array', description: 'Servicios que cobra cada mes o cada año (pólizas, mantenimientos, iguales)',
                      items: { type: 'object', required: %w[name],
                               properties: { name: STR, every: { type: 'integer' },
                                             unit: { type: 'string', enum: CrmBuilder::ExtraPieces::CONTRACT_UNITS },
                                             term_months: { type: 'integer', description: 'Plazo en meses (12)' } } } },
    obligation_types: { type: 'array', description: 'Despachos contables: obligaciones de sus clientes (prende Despacho contable)',
                        items: { type: 'string', enum: Obligations::Presets::LIST.pluck(:key) } },
    contact_fields: { type: 'array', description: 'Datos extra que guarda de cada contacto (cumpleaños, RFC, cómo nos conoció…)',
                      items: { type: 'object', required: %w[name],
                               properties: { name: STR, type: { type: 'string', enum: CrmBuilder::ExtraPieces::FIELD_TYPES },
                                             values: LIST } } },
    teams: { type: 'array', items: STR, description: 'Equipos para repartir conversaciones (Ventas, Soporte…)' },
    file_categories: { type: 'array', items: STR,
                       description: 'Categorías para clasificar los archivos de cada cliente según su giro (Constancia, Planos…)' },
    email_signatures: { type: 'array', description: 'Firmas para sus campañas por correo, solo con datos que él te dio',
                        items: { type: 'object', required: %w[name],
                                 properties: %i[name person role company phone whatsapp email website address].index_with { STR } } },
    campaigns: { type: 'array', description: 'Campañas que quiere hacer; se crean en BORRADOR (él elige canal y a quién y la lanza)',
                 items: { type: 'object', required: %w[name kind],
                          properties: { name: STR, kind: { type: 'string', enum: CrmBuilder::ExtraPieces::CAMPAIGN_KINDS },
                                        what: { type: 'string',
                                                description: 'Qué ofrece, a qué invita o qué pregunta (appointments: lo que hace la empresa)' },
                                        questions: { type: 'array', items: STR,
                                                     description: 'Solo appointments (Conseguir prospectos): hasta 4 preguntas al interesado' } } } },
    examples: { type: 'boolean', description: 'true = al construir deja un ejemplo (contacto, empresa y un caso) para que aprenda viéndolo' },
    features: { type: 'array', items: STR,
                description: 'Claves (key) de lo que YA EXISTE EN KONTROLYA y el cliente va a usar; se suman a las de antes' },
    summary: { type: 'string', description: 'El plan en pocas líneas, como se lo explicaste' }
  }.freeze

  ALL = [
    fn('actualizar_plano', 'Guarda en el plano lo que propones o lo que el cliente corrigió. Manda solo las partes que cambian ' \
                           '(una lista va completa).', { cambios: { type: 'object', properties: PLAN } }, %w[cambios]),
    fn('ver_guia', 'Lee la guía completa de algo de YA EXISTE EN KONTROLYA para explicar cómo empezar a usarlo o dónde se ' \
                   'quita algo.', { clave: { type: 'string', description: 'La clave de la guía (p. ej. tareas_cliente)' } }, %w[clave]),
    fn('pasar_a_asistente', 'Pasa a Dali, el asistente del día a día, una pregunta que no es de construir (cifras, cómo hacer ' \
                            'algo, sus clientes o casos).', { pregunta: STR }, %w[pregunta]),
    fn('anotar_solicitud', 'Anota algo que el cliente pidió y Kontrolya todavía no tiene (ni como pieza ni en YA EXISTE EN ' \
                           'KONTROLYA).', { texto: STR }, %w[texto])
  ].freeze
end
