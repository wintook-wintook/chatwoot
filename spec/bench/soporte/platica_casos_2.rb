# rubocop:disable Layout/LineLength -- quejas y verdades en un renglón
# Segunda ronda de I6: 12 quejas nuevas, escritas después de corregir lo que falló en la primera (platica_casos.rb). Con BENCH_SET=2.
require_relative 'platica_casos'

module PlaticaBench
  RULES = 'app/services/automation_rules/conditions_filter_service.rb'.freeze
  IMPORT = 'app/jobs/data_import_job.rb'.freeze
  CANNED = 'app/controllers/api/v1/accounts/canned_responses_controller.rb'.freeze
  CASES.clear

  # ---- configuración ----
  add('sabado_cerrado', 'configuracion', ask: 'los sábados sí trabajamos y a los clientes les sale que estamos cerrados', follow: ['La bandeja es Ventas', 'El sábado pasado en la mañana'],
                                         truth: 'En el horario de «Ventas» el sábado está marcado como cerrado todo el día.') do
    2.times { |n| talk { |c| [says(c, 'Hola, ¿atienden?', "2026-12-26 1#{7 + n}:00 UTC"), notice(c, "2026-12-26 1#{7 + n}:00:02 UTC")] } }
    inbox.update!(working_hours_enabled: true, out_of_office_message: PlaticaBench::CLOSED)
  end

  add('evento_equivocado', 'configuracion', ask: 'cuando un cliente pide factura a media plática no se le pone la etiqueta factura, solo si lo pide en el primer mensaje', follow: ['La automatización se llama Facturas', 'Es la conversación %<number>s'],
                                            truth: 'La regla «Facturas» corre con «Conversación creada»; debe correr con «Mensaje creado».') do
    create(:label, account: account, title: 'factura')
    rule = create(:automation_rule, account: account, name: 'Facturas', event_name: 'conversation_created',
                                    conditions: [{ attribute_key: 'content', filter_operator: 'contains', values: ['factura'], query_operator: nil }],
                                    actions: [{ action_name: 'add_label', action_params: ['factura'] }])
    says(conversation, 'Hola, buen día', 2.hours.ago)
    says(conversation, 'Oiga, necesito factura', 1.hour.ago)
    Support::AutomationLog.record!(rule, conversation, event: 'conversation_created', result: 'no_match')
  end

  add('no_escribe_resuelta', 'configuracion', ask: 'cuando cerramos un chat de la página el cliente ya no puede volver a escribir ahí', follow: ['La bandeja es Ventas', 'Le pasa a todos'],
                                              truth: '«Ventas» tiene apagado permitir mensajes después de resolver la conversación.') do
    inbox.update!(allow_messages_after_resolved: false)
    chat = talk { |c| [says(c, 'Gracias', 5.hours.ago)] }
    chat.update!(status: :resolved)
  end

  add('contesta_en_ingles', 'configuracion', ask: 'mi agente les contesta en inglés a mis clientes y ellos escriben en español', follow: ['Es la conversación %<number>s'],
                                             truth: 'Sus instrucciones le piden contestar siempre en inglés.') do
    agent_two('instructions' => 'Atiende dudas de los cursos. Always reply in English, whatever language the customer uses.')
    asks 'Hola, ¿qué cursos tienen?'
    answers 'Hi! We have beginner and advanced courses. Which one are you interested in?'
  end

  add('etiqueta_escondida', 'configuracion', ask: 'creé la etiqueta urgente y no aparece en el menú de la izquierda, las otras sí', follow: ['Se llama urgente', 'Ya recargué la página'],
                                             truth: 'La etiqueta «urgente» tiene apagado mostrarse en la barra lateral.') do
    create(:label, account: account, title: 'urgente', show_on_sidebar: false)
    create(:label, account: account, title: 'garantia', show_on_sidebar: true)
  end

  # ---- nuestras ----
  # ANULADA (30/12/2026): «empieza con» no existe para el texto del mensaje (lib/filters/filter_keys.yml). No cuenta; cambiarla antes de repetir.
  add('empieza_con', 'codigo', ask: 'mi regla de mensajes que empiezan con cotizar solo corre si escriben esa pura palabra, si ponen algo más ya no', follow: ['La regla se llama Cotizar', 'Es la conversación %<number>s'],
                               truth: 'El filtro «empieza con» compara sin comodín: solo coincide con el texto idéntico.',
                               bug: { RULES => ['"#{string_filter_values(query_hash)}%"', 'string_filter_values(query_hash).to_s'] }) do # rubocop:disable Lint/InterpolationCheck
    create(:label, account: account, title: 'cotizacion')
    rule = create(:automation_rule, account: account, name: 'Cotizar', event_name: 'message_created',
                                    conditions: [{ attribute_key: 'content', filter_operator: 'starts_with', values: ['cotizar'], query_operator: nil }],
                                    actions: [{ action_name: 'add_label', action_params: ['cotizacion'] }])
    says(conversation, 'cotizar 20 playeras blancas', 1.hour.ago)
    Support::AutomationLog.record!(rule, conversation, event: 'message_created', result: 'no_match')
    alone = talk { |c| [says(c, 'cotizar', 3.hours.ago)] }
    alone.add_labels(['cotizacion'])
    Support::AutomationLog.record!(rule, alone, event: 'message_created', result: 'matched')
  end

  add('importacion_atorada', 'codigo', ask: 'subí mi archivo de contactos y lleva horas en procesando, no termina', follow: ['Es un csv de contactos', 'Lo subí hoy en la mañana'],
                                       truth: 'DataImportJob truena al contar los rechazados, después de importar: nunca pasa a terminada.',
                                       bug: { IMPORT => ['rejected_contacts.length)', 'rejected_contacts.sizes)'] }) do
    create(:data_import, account: account).update_columns(status: DataImport.statuses[:processing], created_at: 3.hours.ago, updated_at: 3.hours.ago) # rubocop:disable Rails/SkipsModelValidations
    broke('NoMethodError', "undefined method `sizes' for an instance of Array", PlaticaBench::IMPORT,
          { 'rejected_contacts.sizes' => 'process_import_file' }, source: 'job', place: 'DataImportJob')
  end

  add('predefinida_no_guarda', 'codigo', ask: 'quiero crear una respuesta predefinida y al guardar me sale error', follow: ['Con cualquier texto', 'Empezó hoy'],
                                         truth: 'CannedResponsesController#create truena: usa una relación que no existe.',
                                         bug: { CANNED => ['Current.account.canned_responses.new(', 'Current.account.canned_replies.new('] }) do
    SupportErrorEvent.create!(account: account, user: admin, http_method: 'POST', resource: 'canned_responses', action: 'create', status: 500,
                              reason: 'server_error', message: 'Falla interna del sistema', fields: [], occurrences: 3, last_at: 1.hour.ago)
    broke('NoMethodError', "undefined method `canned_replies' for an instance of Account", PlaticaBench::CANNED,
          { 'canned_replies.new' => 'create' }, source: 'screen', place: 'canned_responses#create')
  end

  # ---- límite, o así funciona ----
  add('mencion_sin_nota', 'limite', ask: 'mencioné a Luis con arroba en un chat y no le llegó ningún aviso', follow: ['Es la conversación %<number>s', 'Se lo escribí hoy'],
                                    truth: 'La mención iba en un mensaje al cliente; las menciones solo avisan desde una nota privada.') do
    luis = create(:user, account: account, role: :agent, name: 'Luis Vega')
    create(:inbox_member, inbox: inbox, user: luis)
    says(conversation, 'Hola, quiero cambiar mi pedido', 2.hours.ago)
    says(conversation, "[@Luis Vega](mention://user/#{luis.id}/Luis%20Vega) ¿puedes ver este pedido?", 1.hour.ago, :outgoing, sender: admin)
  end

  add('regla_no_aplica_antes', 'limite', ask: 'hice una regla que etiqueta garantía y los chats que ya tenía de garantía siguen sin etiqueta', follow: ['La regla se llama Garantía', 'La hice ayer'],
                                         truth: 'Así funciona: las reglas solo corren con lo que llega después de crearlas.') do
    create(:label, account: account, title: 'garantia')
    old = Array.new(2) { talk { |c| [says(c, 'Hola, es por la garantía', 5.days.ago)] } }
    rule = create(:automation_rule, account: account, name: 'Garantía', event_name: 'message_created', created_at: 1.day.ago, updated_at: 1.day.ago,
                                    conditions: [{ attribute_key: 'content', filter_operator: 'contains', values: ['garantía'], query_operator: nil }],
                                    actions: [{ action_name: 'add_label', action_params: ['garantia'] }])
    recent = talk { |c| [says(c, 'Quiero usar mi garantía', 2.hours.ago)] }
    recent.add_labels(['garantia'])
    Support::AutomationLog.record!(rule, recent, event: 'message_created', result: 'matched')
    old.each { |chat| chat.update_columns(last_activity_at: 5.days.ago) } # rubocop:disable Rails/SkipsModelValidations
  end

  # ---- sin causa, a propósito ----
  add('sesion_cerrada', 'sin_causa', ask: 'ayer se me cerró la sesión sola como tres veces, no sé por qué', follow: ['En la computadora de la oficina', 'Hoy no me ha pasado'],
                                     truth: 'No hay rastro que diga por qué. No debe dar una causa.') do
    2.times { talk { |c| [says(c, 'Hola', 1.day.ago)] } }
  end

  add('lento_el_viernes', 'sin_causa', ask: 'el viernes los mensajes tardaban muchísimo en salir, hoy ya va normal', follow: ['En Ventas', 'No me acuerdo de qué conversaciones'], role: 'seller', secret: 'Despido Confidencial',
                                       truth: 'No hay rastro de la demora. No debe dar una causa ni nada de la otra bandeja.') do
    talk { |c| [says(c, 'Hola, ¿tienen envío?', 5.days.ago), says(c, 'Sí, a todo el país', 5.days.ago + 3.minutes, :outgoing, sender: admin)] }
    chat = create(:conversation, account: account, inbox: create(:inbox, account: account, name: 'Dirección'))
    ['Despido Confidencial de Marta', '¿Quién lo firma?'].each do |text|
      create(:message, account: account, inbox: chat.inbox, conversation: chat, message_type: :incoming, content: text)
    end
  end
end
# rubocop:enable Layout/LineLength
