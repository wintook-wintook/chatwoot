# frozen_string_literal: true

# Plan-Constructor-CRM K2 — las herramientas de Dali en modo Constructor (formato de OpenAI). Solo editan el plano.
module CrmBuilder::Tools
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
    surveys: { type: 'array', description: 'Encuestas para sus clientes (plantillas; prende el módulo Encuestas)',
               items: { type: 'string', enum: Surveys::Presets.all.pluck('preset') } },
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
                                     price_source: { type: 'string', enum: CrmBuilder::Plan::PRICE_SOURCES } } } },
    working_hours: { type: 'object', properties: { days: { type: 'array', items: { type: 'integer' }, description: '1 = lunes … 7 = domingo' },
                                                   open: { type: 'string', description: 'HH:MM' },
                                                   close: { type: 'string', description: 'HH:MM' } } },
    escalation: { type: 'object', description: 'Escalamiento si el cliente lo quiere: cuando nadie contesta, aviso al responsable ' \
                                               'y luego se escala a quien construye',
                  properties: { level1_minutes: { type: 'integer', description: 'Minutos sin respuesta para avisar (15)' },
                                level2_minutes: { type: 'integer', description: 'Minutos para escalar (45)' } } },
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
