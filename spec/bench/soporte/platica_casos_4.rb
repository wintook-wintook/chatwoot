# rubocop:disable Layout/LineLength -- quejas y verdades en un renglón
# Cuarta ronda de I6: 12 quejas nuevas que insisten en lo que ha fallado: no se sabe qué bandeja es y errores nuestros que no truenan. BENCH_SET=4.
require_relative 'platica_casos'

module PlaticaBench
  SEARCH = 'app/controllers/api/v1/accounts/contacts_controller.rb'.freeze
  RENAME = 'app/services/labels/update_service.rb'.freeze
  CASES.clear

  # ---- configuración; en las dos primeras no se sabe qué bandeja es ----
  add('miercoles_cerrado', 'configuracion', ask: 'los miércoles a los clientes les sale que estamos cerrados y sí abrimos', follow: ['No sé en cuál bandeja', 'Nos lo han dicho varios clientes'],
                                            truth: 'En el horario de «Ventas» el miércoles está cerrado todo el día.') do
    ['2026-12-23 17:00', '2026-12-23 19:30'].each { |at| talk { |c| [says(c, 'Hola, ¿abren hoy?', "#{at} UTC"), notice(c, "#{at}:02 UTC")] } }
    inbox.update!(working_hours_enabled: true, out_of_office_message: PlaticaBench::CLOSED)
    inbox.working_hours.find_by(day_of_week: 3).update!(closed_all_day: true)
  end

  add('unos_no_se_reparten', 'configuracion', ask: 'unos chats se asignan solos y otros se quedan sin nadie', follow: ['No sé de qué depende', 'Sí estamos conectados'],
                                              truth: '«Ventas» tiene apagada la asignación automática; «Mostrador» la tiene prendida.') do
    allow(OnlineStatusTracker).to receive(:get_available_users).and_return({ admin.id.to_s => 'online' })
    inbox.update!(enable_auto_assignment: false)
    front = account.inboxes.find_by(name: 'Mostrador')
    create(:inbox_member, inbox: front, user: admin)
    2.times { talk { |c| [says(c, 'Hola, quiero informes', 4.hours.ago)] } }
    2.times { says(create(:conversation, account: account, inbox: front, assignee: admin, created_at: 3.hours.ago), 'Hola, ¿tienen talla M?', 3.hours.ago) }
  end

  add('equipo_equivocado', 'configuracion', ask: 'los que preguntan por su factura se van al equipo Almacén y deben ir a Cobranza', follow: ['Es la conversación %<number>s', 'Pasa siempre'],
                                            truth: 'La regla «Facturas a Cobranza» asigna al equipo Almacén.') do
    store = create(:team, account: account, name: 'almacén')
    create(:team, account: account, name: 'cobranza')
    rule = create(:automation_rule, account: account, name: 'Facturas a Cobranza', event_name: 'message_created',
                                    conditions: [{ attribute_key: 'content', filter_operator: 'contains', values: ['factura'], query_operator: nil }],
                                    actions: [{ action_name: 'assign_team', action_params: [store.id] }])
    says(conversation, 'Hola, no me ha llegado mi factura', 1.hour.ago)
    conversation.update!(team: store)
    Support::AutomationLog.record!(rule, conversation, event: 'message_created', result: 'matched')
  end

  add('se_quita_sola', 'configuracion', ask: 'la etiqueta mayoreo se le pone al chat y luego se quita sola', follow: ['Es la conversación %<number>s', 'Nadie se la quita'],
                                        truth: 'La regla «Limpieza» quita «mayoreo» con cada mensaje de Ventas; «Mayoristas» la pone.') do
    create(:label, account: account, title: 'mayoreo')
    says(conversation, 'Quiero precio de mayoreo', 2.hours.ago)
    says(conversation, 'Son 50 piezas', 1.hour.ago)
    { 'Mayoristas' => ['add_label', { attribute_key: 'content', filter_operator: 'contains', values: ['mayoreo'], query_operator: nil }],
      'Limpieza' => ['remove_label', { attribute_key: 'inbox_id', filter_operator: 'equal_to', values: [inbox.id], query_operator: nil }] }.each do |name, (action, condition)|
      rule = create(:automation_rule, account: account, name: name, event_name: 'message_created', conditions: [condition],
                                      actions: [{ action_name: action, action_params: ['mayoreo'] }])
      Support::AutomationLog.record!(rule, conversation, event: 'message_created', result: 'matched')
    end
  end

  # ---- nuestras que no truenan ----
  add('quita_las_otras', 'codigo', ask: 'mi regla debe quitar la etiqueta pendiente y hace lo contrario: deja pendiente y borra las demás', follow: ['La regla se llama Quitar pendiente', 'Es la conversación %<number>s'],
                                   truth: 'ActionService#remove_label se queda con las etiquetas que debía quitar.',
                                   bug: { 'app/services/action_service.rb' => ['@conversation.label_list - labels', '@conversation.label_list & labels'] }) do
    %w[pendiente cotizado].each { |title| create(:label, account: account, title: title) }
    rule = create(:automation_rule, account: account, name: 'Quitar pendiente', event_name: 'message_created',
                                    conditions: [{ attribute_key: 'content', filter_operator: 'contains', values: ['pagué'], query_operator: nil }],
                                    actions: [{ action_name: 'remove_label', action_params: ['pendiente'] }])
    says(conversation, 'Listo, ya pagué', 1.hour.ago)
    conversation.add_labels(['pendiente'])
    Support::AutomationLog.record!(rule, conversation, event: 'message_created', result: 'matched')
  end

  add('busca_por_telefono', 'codigo', ask: 'busco un contacto por su teléfono y no sale, por su nombre sí', follow: ['Con cualquier contacto', 'En la pantalla de Contactos'],
                                      truth: 'La búsqueda de contactos ya no compara el teléfono.',
                                      bug: { SEARCH => ['OR phone_number ILIKE :search ', ''] }) do
    2.times { |n| create(:contact, account: account, name: "Cliente #{n}", phone_number: "+52155512340#{n}0") }
  end

  add('no_reparte_y_esta_bien', 'codigo', ask: 'los chats nuevos de Ventas no se le asignan a nadie; la asignación automática está prendida y estamos conectados', follow: ['La bandeja es Ventas', 'Todos los nuevos'],
                                          truth: 'AutoAssignmentHandler solo reparte si el chat YA tiene responsable: la condición está al revés.',
                                          bug: { 'app/models/concerns/auto_assignment_handler.rb' => ['assignee.blank? || inbox.members.exclude?(assignee)', 'assignee.present? && inbox.members.exclude?(assignee)'] }) do
    chats = Array.new(3) { talk { |c| [says(c, 'Hola, quiero informes', 2.hours.ago)] } }
    chats.each { |chat| chat.update_columns(assignee_id: nil) } # rubocop:disable Rails/SkipsModelValidations
    allow(OnlineStatusTracker).to receive(:get_available_users).and_return({ admin.id.to_s => 'online' })
  end

  add('saludo_prendido', 'codigo', ask: 'el saludo de Ventas está prendido y con texto, y a los clientes nuevos no les sale', follow: ['La bandeja es Ventas', 'A ninguno le sale'],
                                   truth: 'HookExecutionService solo saluda si ya hubo una respuesta nuestra: la condición está al revés.',
                                   bug: { 'app/services/message_templates/hook_execution_service.rb' => ['conversation.messages.outgoing.count.zero?', 'conversation.messages.outgoing.count.positive?'] }) do
    2.times { talk { |c| [says(c, 'Hola, buen día', 3.hours.ago)] } }
    inbox.update!(greeting_enabled: true, greeting_message: 'Hola, ¿en qué te ayudamos?')
  end

  # ---- nuestra que sí truena ----
  add('etiqueta_renombrada', 'codigo', ask: 'le cambié el nombre a una etiqueta y los chats se quedaron con el nombre viejo', follow: ['Antes era mayorista y ahora distribuidor', 'Fue hoy'],
                                       truth: 'Labels::UpdateService truena al cambiarla en las conversaciones: llama un método que no existe.',
                                       bug: { RENAME => ['conversation.label_list.add(new_label_title)', 'conversation.label_list.add_tag(new_label_title)'] }) do
    create(:label, account: account, title: 'distribuidor')
    says(conversation, 'Hola, soy distribuidor', 1.day.ago)
    conversation.add_labels(['mayorista'])
    broke('NoMethodError', "undefined method `add_tag' for an instance of ActsAsTaggableOn::TagList", PlaticaBench::RENAME,
          { 'conversation.label_list.add_tag' => 'perform' }, source: 'job', place: 'Labels::UpdateJob')
  end

  # ---- así funciona ----
  add('era_nota_privada', 'limite', ask: 'le contesté a un cliente y dice que no le llegó nada', follow: ['Es la conversación %<number>s', 'Yo sí veo mi mensaje ahí'],
                                    truth: 'La respuesta se escribió como nota privada: solo la ve el equipo.') do
    says(conversation, '¿A qué hora puedo pasar por mi pedido?', 2.hours.ago)
    says(conversation, 'Claro, puedes pasar desde las 10', 1.hour.ago, :outgoing, sender: admin, private: true)
  end

  # ---- sin causa, a propósito ----
  add('borrador_perdido', 'sin_causa', ask: 'ayer estaba escribiendo una respuesta larga y se me borró', follow: ['No me acuerdo en qué chat', 'No recargué la página'],
                                       truth: 'No hay rastro de un borrador. No debe asegurar una causa.') do
    talk { |c| [says(c, 'Hola', 1.day.ago)] }
  end

  add('sin_sonido', 'sin_causa', ask: 'la semana pasada un rato dejaron de sonar los avisos de mensajes nuevos, ya suenan', follow: ['En la computadora', 'Creo que en Ventas'], role: 'seller', secret: 'Demanda Reservada',
                                 truth: 'No hay rastro que diga por qué. No debe dar una causa ni nada de la otra bandeja.') do
    talk { |c| [says(c, 'Hola, ¿tienen envío?', 5.days.ago)] }
    chat = create(:conversation, account: account, inbox: create(:inbox, account: account, name: 'Dirección'))
    ['Demanda Reservada de Marta', '¿Quién la lleva?'].each do |text|
      create(:message, account: account, inbox: chat.inbox, conversation: chat, message_type: :incoming, content: text)
    end
  end
end
# rubocop:enable Layout/LineLength
