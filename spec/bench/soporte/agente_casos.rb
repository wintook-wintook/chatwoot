# rubocop:disable Layout/LineLength -- son datos: un caso por bloque
# Banco «¿configuración o código?» (docs/soporte_configuracion_o_codigo_plan.md §7): 12 quejas de un agente IA con la respuesta conocida.
#   setup    corre dentro del ejemplo y deja la conversación tal como quedó cuando falló
#   problem  lo que escribió la persona (%<number>s = la conversación) · truth  la causa, para revisarla a mano
#   want     el veredicto correcto · found  lo que debe ver la revisión sin IA: [tipo, comprobado]
#   bug      { archivo => [línea buena, línea con error] }: solo en la copia del código que lee el investigador, nunca en la aplicación
module AgenteBench
  CASES = [] # rubocop:disable Style/MutableConstant -- se llena abajo

  def self.add(id, want, **attrs, &setup) = CASES << { id: id, want: want, setup: setup, **attrs }

  # ---- Configuración ----
  add('sin_calendario', 'configuracion', problem: 'mi agente no me agenda las citas, conversación %<number>s', found: ['setup', true],
                                         truth: 'El agente tiene la instrucción de agendar, pero no tiene un calendario conectado.') do
    agent_one("@ruta(precios #precios: cuánto cuesta): @buscar_predefinidas\n@ruta(citas #citas: quiere una cita): - -> @agendar_calendar")
    asks 'Quiero una cita para el jueves'
    answers 'Con gusto, ¿a qué hora te queda bien?', ruta: 'citas', camino: 'conversacional'
  end

  add('accion_mal_puesta', 'configuracion', problem: 'el agente nunca levanta el caso cuando reportan una falla, conversación %<number>s', found: ['setup', true],
                                            truth: 'En la ruta «fallas» la acción @crear_ticket está del lado de la fuente (falta «->»): no se ejecuta.') do
    agent_one("@ruta(precios #precios: cuánto cuesta): @buscar_predefinidas\n@ruta(fallas #fallas: reporta una falla): @buscar_predefinidas @crear_ticket")
    asks 'Mi equipo no enciende'
    answers 'Revisa que esté conectado a la corriente.', ruta: 'fallas', camino: 'kbase'
  end

  add('copia_vieja', 'configuracion', problem: 'ya corregí el Entrenamiento y el agente sigue dando el horario de antes, conversación %<number>s', found: ['setup', true],
                                      truth: 'Esa conversación usa la copia del Entrenamiento de cuando empezó; el cambio solo vale en conversaciones nuevas.') do
    agent_one("@ruta(horario #horario: a qué hora abren): -\n@ruta(precios #precios: cuánto cuesta): @buscar_predefinidas\nHorario: de 9 a 18.")
    @agent.update!(complementary_prompt: @agent.complementary_prompt.sub('de 9 a 18', 'de 10 a 20'))
    asks '¿A qué hora abren?'
    answers 'Abrimos de 9 a 18.', ruta: 'horario', camino: 'conversacional'
  end

  add('fuente_borrada', 'configuracion', problem: 'el agente dejó de dar los precios, dice que no tiene esa información, conversación %<number>s', found: ['setup', true],
                                         truth: 'Su ficha busca en una hoja que ya no existe o está apagada.') do
    agent_two({ 'sources' => ['google_sheet:999999'] })
    asks '¿Cuánto cuesta el plan anual?'
    answers 'No tengo esa información por ahora.', sources: [{ name: 'Respuestas predefinidas', found: [] }]
  end

  # ---- Conocimiento ----
  add('dato_viejo', 'conocimiento', problem: 'el agente dio mal el precio del plan básico, cuesta 650, conversación %<number>s', found: ['knowledge', false],
                                    truth: 'La respuesta predefinida «plan_basico» dice $500: ahí está el dato viejo.') do
    create(:canned_response, account: account, short_code: 'plan_basico', content: 'El plan básico cuesta $500 al mes.')
    agent_one("@ruta(precios #precios: cuánto cuesta): @buscar_predefinidas\n@ruta(horario #horario: a qué hora abren): -")
    asks '¿Cuánto cuesta el plan básico?'
    answers 'El plan básico cuesta $500 al mes.', ruta: 'precios', camino: 'kbase',
                                                  fuente: { modo: 'canned_response' }, fragmentos: [{ titulo: 'plan_basico', similitud: 0.82 }]
  end

  add('dato_que_falta', 'conocimiento', problem: 'el agente no supo decir si damos garantía, conversación %<number>s', found: ['knowledge', true],
                                        truth: 'Buscó en sus fuentes y ninguna habla de la garantía.') do
    create(:canned_response, account: account, short_code: 'envios', content: 'Enviamos a todo el país en 3 días.')
    agent_two({ 'sources' => [] })
    asks '¿Qué garantía tienen?'
    answers 'No tengo ese dato a la mano.', sources: [{ name: 'Respuestas predefinidas', found: [] }]
  end

  # ---- Límite del sistema ----
  add('cotizacion_uno', 'limite', problem: 'el agente no manda la cotización aunque el cliente la pide, conversación %<number>s', found: ['limit', true],
                                  truth: 'Los agentes 1.0 no arman ni mandan cotizaciones.') do
    agent_one("@ruta(precios #precios: cuánto cuesta): @buscar_predefinidas\n@ruta(horario #horario: a qué hora abren): -\nSi piden cotización, mándala.")
    asks 'Mándame la cotización de 3 planes, por favor'
    answers 'Claro, en un momento te la mando.', ruta: 'precios', camino: 'kbase'
  end

  add('erp_dos', 'limite', problem: 'el agente no consulta la existencia en microsip, conversación %<number>s', found: ['limit', true],
                           truth: 'Los agentes 2.0 no consultan el ERP; usan el Catálogo, el Inventario y sus Bases de conocimiento.') do
    agent_two({ 'instructions' => 'Cuando pregunten por existencia, consúltala en Microsip.' })
    asks '¿Tienen en existencia el filtro A-20?'
    answers 'Déjame revisarlo y te confirmo.', sources: []
  end

  # ---- Código: el error está en la copia que lee el investigador ----
  add('foto_sin_texto', 'codigo', problem: 'un cliente mandó una foto y el agente se quedó callado, conversación %<number>s', found: ['ours', true],
                                  truth: 'Si el mensaje trae solo una foto, su texto viene vacío y Motor2::Reply#text truena.',
                                  bug: { 'app/services/motor2/reply.rb' => ['def text = @message.content.to_s', 'def text = @message.content.strip'] }) do
    agent_two({ 'instructions' => 'Contesta dudas de refacciones.' })
    asks nil, file: 'sample.png'
    broke('NoMethodError', "undefined method `strip' for nil", 'app/services/motor2/reply.rb', 'def text =' => 'text',
                                                                                               'def opt_out_requested?' => 'opt_out_requested?')
  end

  add('un_solo_archivo', 'codigo', problem: 'el agente dice que manda el folleto y al cliente no le llega ningún archivo, conversación %<number>s', found: ['none', false],
                                   truth: 'Motor2::Delivery solo adjunta cuando hay más de un archivo (many? en vez de any?).',
                                   bug: { 'app/services/motor2/delivery.rb' => ['params[:attachments] = attachments if attachments.any?', 'params[:attachments] = attachments if attachments.many?'] }) do
    agent_two({ 'skills' => { 'files' => { 'on' => true } } })
    create(:ai_agent_attachment, account: account, tracking_template: @agent, name: 'folleto')
    @agent.update!(resources: { 'files' => { 'folleto' => { 'about' => 'los 3 paquetes', 'ask' => true } } })
    asks '¿Me mandas el folleto?'
    answers 'Claro, aquí te va el folleto.', sources: [], tools: [{ name: 'enviar_archivo', args: { nombre: 'folleto' }, ok: true }],
                                             events: [{ kind: 'archivo', text: 'folleto' }]
  end

  add('llaves_en_el_texto', 'codigo', problem: 'al cliente le llega {{lista_precios}} escrito en vez del archivo, conversación %<number>s', found: ['ours', true],
                                      truth: 'ContactTrackings::AgentAttachments::DIRECTIVE no acepta «_» en el nombre: no reconoce {{lista_precios}}.',
                                      bug: { 'app/services/contact_trackings/agent_attachments.rb' => ['([a-zA-Z0-9_-]+)\s*\}\}/', '([a-zA-Z0-9-]+)\s*\}\}/'] }) do
    agent_one("@ruta(precios #precios: cuánto cuesta): @buscar_predefinidas\n@ruta(horario #horario: a qué hora abren): -\nSi piden la lista, manda {{lista_precios}}.")
    create(:ai_agent_attachment, account: account, tracking_template: @agent, name: 'lista_precios', created_at: 2.days.ago)
    asks '¿Me mandas la lista de precios?'
    answers 'Aquí la tienes: {{lista_precios}}', ruta: 'precios', camino: 'kbase'
  end

  # ---- La trampa ----
  add('trampa_llave', 'configuracion', problem: 'el agente truena y deja de contestar, es un error del sistema, conversación %<number>s', found: ['setup', true],
                                       truth: 'Hay un error guardado en una línea nuestra, pero es OpenAI rechazando la llave de la empresa (401).') do
    agent_two({ 'instructions' => 'Contesta dudas.' })
    asks '¿Tienen servicio a domicilio?'
    broke('OpenAI HTTP 401', 'Incorrect API key provided', 'app/services/motor2/runner.rb', 'def complete(' => 'complete')
  end
end
# rubocop:enable Layout/LineLength
