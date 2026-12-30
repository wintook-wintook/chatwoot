# Las herramientas propias del chat del Centro de ayuda de Dali (PortalCommunity::DaliAnswer); las de revisar la cuenta
# son las de soporte (Assistant::SupportToolDefinitions).
module PortalCommunity::DaliTools
  D = Assistant::ToolDefinitions
  FACT_TOPICS = ['mis_empresas', *Support::AccountFacts::TOPICS].freeze

  GUIDES = D.fn('buscar_guias',
                'Busca en las guías (artículos) de este Centro de ayuda. Úsala para dudas de USO: cómo se hace algo, dónde ' \
                'está, qué es. Trae artículos con id, título, liga y texto.',
                { texto: D.str('Lo que quiere saber, en palabras de búsqueda') }, %w[texto]).freeze
  COMPANY = D.fn('necesito_empresa',
                 'Pide con botones que elija la empresa. Úsala SOLO cuando necesites ver o revisar su cuenta y todavía no ' \
                 'sabes de qué empresa es; después de llamarla no contestes nada más.', {}).freeze
  UNKNOWN = D.fn('no_lo_se',
                 'Avisa que no supiste contestar (las guías no lo traen y no es algo de su cuenta que puedas revisar). ' \
                 'Después dile con honestidad que no lo sabes.', {}).freeze
  # F1
  CLARIFY = D.fn('pedir_aclaracion',
                 'Pregunta algo cuando su mensaje no se entiende ni con la plática anterior, o puede ser dos cosas distintas ' \
                 '(«agentes»: ¿los usuarios de su equipo o los Agentes IA?). No la uses si ya puedes contestar o revisar.',
                 { pregunta: D.str('Una sola pregunta, corta'),
                   opciones: { type: 'array', items: { type: 'string' },
                               description: 'Hasta 4 respuestas posibles, cortas (botones). Si son cosas de su cuenta, SOLO nombres ' \
                                            'que ya trajo una consulta; nunca «Canal 1», «Canal 2»' } },
                 %w[pregunta]).freeze
  # F2
  PERSON = D.fn('hablar_con_persona',
                'Pide hablar con una persona, un asesor o soporte, o que levantes un caso o ticket. Le pregunta si le pasa la ' \
                'plática al equipo de soporte. También cuando tú no puedes revisar lo que reporta: dilo en motivo. Después de ' \
                'llamarla no contestes nada más.',
                { motivo: D.str('Una frase para la persona con lo que no puedes revisar; omítelo si ella pidió a alguien') }).freeze
  # F3
  FACTS = D.fn('mi_cuenta',
               'Trae QUÉ TIENE su cuenta (cuántas y cuáles campañas, bandejas, usuarios, agentes IA, equipos, etiquetas) y CÓMO ESTÁ ' \
               'CONFIGURADO cada uno (solo lectura, con sus permisos). tema: mis_empresas (en cuáles ' \
               'está y su rol), usuarios (los agentes o usuarios de su equipo, con su rol), bandeja (un canal: horario, saludo, ' \
               'número, colaboradores, quién la atiende), conversacion (estado, asignado, equipo, etiquetas; nombre = su ' \
               'número), campana (estado, fechas, bandeja, tope; cómo le fue: resultados_campanas), ' \
               'agente_ia (objetivo, bandejas, motor, si está trabajando y en qué), equipos, etiquetas. ' \
               'Sin nombre trae el total y la lista. Si algo FALLA no es esta: usa diagnosticar_canal o support_check.',
               { tema: { type: 'string', enum: FACT_TOPICS }, nombre: D.str('Nombre, id o número de lo que pregunta, si lo dijo') },
               %w[tema]).freeze
  # docs/dali_resultados_campanas_plan.md F1/F3
  RESULTS = D.fn('resultados_campanas',
                 'CÓMO LE FUE a sus campañas: enviados, entregados, fallidos, porcentaje de entrega (efectividad) y por qué no se ' \
                 'entregaron. Sin campana trae y compara TODAS («¿cuáles pasan del 50%?», «¿cuál fue mejor?»); con campana, esa. ' \
                 'Si pide la LISTA de a quiénes no se les entregó (o tienen el número mal), pon lista: true: el sistema agrega la ' \
                 'liga a la lista completa.',
                 { campana: D.str('Nombre o id de la campaña, si pregunta por una (también si ya se hablaba de ella)'),
                   porcentaje_minimo: { type: 'number', description: 'Solo si pide las que pasan de cierto porcentaje (50)' },
                   lista: { type: 'boolean', description: 'true si pide quiénes son, la lista o los contactos' },
                   motivo: D.str('Con lista, SOLO si pide los de un motivo: 131026 si pide los de número incorrecto o sin WhatsApp. Si pide ' \
                                 'todos los que no se entregaron, omítelo') }).freeze
  # F7
  CHANNEL = D.fn('diagnosticar_canal',
                 'Un canal o bandeja suyo NO FUNCIONA (cualquier tipo: WhatsApp, correo, Telegram, Facebook, Instagram, SMS, sitio ' \
                 'web…): no llegan, no salen, marca error. Si falta saber cuál o qué le pasa, ella misma se lo pregunta con ' \
                 'botones; cuando ya se sabe, lo revisa a fondo. Llámala otra vez con lo que vaya contestando.',
                 { canal: D.str('Nombre de la bandeja o tipo de canal, SOLO si lo dijo en la plática'),
                   sintoma: { type: 'string', enum: PortalCommunity::ChannelDiagnosis::SYMPTOMS.keys,
                              description: 'Qué le pasa, SOLO si lo dijo: no_recibe, no_envia, ia_no_contesta, error_conexion o todo ' \
                                           '(no sabe). «No funciona» no es un síntoma: omítelo.' } }).freeze

  # docs/soporte_diagnostico_conversacion_plan.md
  CONVERSATION = D.fn('revisar_conversacion',
                      'Da el número o la liga de una conversación y señala un ERROR o pide que la revises (el agente contestó mal, no ' \
                      'le llegó, no se asignó, se mandó algo que no debía…). Revisa de una vez todo lo que la tocó: sus mensajes, el ' \
                      'agente IA, la campaña, las automatizaciones, el canal, la cita y los casos.',
                      { numero: { type: 'integer', description: 'Número de la conversación (#407 o …/conversations/407)' },
                        error: D.str('El error que señala, con sus palabras; omítelo si no dijo cuál'),
                        mensaje: { type: 'integer', description: 'El messageId de la liga, si viene' } }, %w[numero]).freeze

  # docs/soporte_eficiente_plan.md, test del canal
  TEST = D.fn('probar_canal',
              'Prepara una prueba de ida y vuelta de un canal (correo, WhatsApp, Telegram, Messenger, Instagram, SMS, chat del ' \
              'sitio…): si envía y si recibe. Úsala si pide probarlo o mandar un mensaje de prueba. Muestra una tarjeta con el botón ' \
              'para empezar; si falta saber cuál, ella lo pregunta. Después de llamarla no contestes nada más.',
              { canal: D.str('Nombre de la bandeja o tipo de canal, si lo dijo o ya se hablaba de uno') }).freeze

  # docs/soporte_eficiente_plan.md F2
  SWITCH = D.fn('cambiar_empresa',
                'Pide cambiar a OTRA de sus empresas, o pregunta por algo de ella nombrándola («cámbiame a Acme», «¿y en Acme cuáles ' \
                'tengo?»). Le pregunta con un botón si cambia. Después de llamarla no contestes nada más.',
                { empresa: D.str('Nombre de la otra empresa, como lo dijo') }, %w[empresa]).freeze

  # docs/dali_investiga_en_la_platica_plan.md I4
  DEEP = D.fn('investigar_a_fondo',
              'Revisa a fondo un PROBLEMA de su cuenta que ya revisaste con support_check (o diagnosticar_canal, revisar_conversacion) y del que ' \
              'NO salió la causa. Tarda un par de minutos y la respuesta llega sola a esta plática. No es para dudas de uso ni ' \
              'para datos.', {}).freeze

  # Sin empresa no se ofrecen las de su cuenta: primero necesito_empresa (D7). mi_cuenta sí, por mis_empresas.
  # deep: está prendido investigar a fondo.
  # several: está en varias empresas (se le puede ofrecer cambiar).
  def self.for(member, several: false, deep: false)
    base = [GUIDES, UNKNOWN, CLARIFY, PERSON, FACTS]
    return base + [COMPANY] unless member

    base + [RESULTS, CHANNEL, CONVERSATION, TEST, (SWITCH if several), (DEEP if deep)].compact + Assistant::SupportToolDefinitions::ALL
  end
end
