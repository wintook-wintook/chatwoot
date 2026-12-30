# rubocop:disable Layout/LineLength -- quejas y verdades en un renglón
# Tercera ronda de I6: 12 quejas nuevas, escritas después de corregir lo que falló en la segunda. Con BENCH_SET=3. Se revisó en el código que cada una
# pueda pasar de verdad.
require_relative 'platica_casos'

module PlaticaBench
  MERGE = 'app/actions/contact_merge_action.rb'.freeze
  REPLY_MAILER = 'app/mailers/conversation_reply_mailer.rb'.freeze
  CASES.clear

  # ---- configuración ----
  add('cierra_temprano', 'configuracion', ask: 'cerramos a las 7 y desde las 4 de la tarde a los clientes les sale que ya cerramos', follow: ['Entre semana', 'No sé en cuál bandeja, nos dijeron varios clientes'],
                                          truth: 'El horario de «Ventas» cierra a las 16:00. No dijo la bandeja: «Mostrador» y «Soporte» no tienen que ver.') do
    ['2026-12-28 22:30', '2026-12-29 23:10'].each { |at| talk { |c| [says(c, 'Hola, ¿siguen ahí?', "#{at} UTC"), notice(c, "#{at}:02 UTC")] } }
    inbox.update!(working_hours_enabled: true, out_of_office_message: PlaticaBench::CLOSED)
    inbox.working_hours.where(closed_all_day: false).find_each { |day| day.update!(close_hour: 16, close_minutes: 0) }
  end

  add('equipo_no_reparte', 'configuracion', ask: 'paso un chat al equipo Cobros y no se le asigna a nadie del equipo', follow: ['Es la conversación %<number>s', 'Sofía está en el equipo y conectada'],
                                            truth: 'El equipo «Cobros» tiene apagada la asignación automática.') do
    allow(OnlineStatusTracker).to receive(:get_available_users).and_return({ admin.id.to_s => 'online' })
    team = create(:team, account: account, name: 'cobros', allow_auto_assign: false)
    team.add_member(admin.id)
    says(conversation, 'Quiero pagar mi factura', 1.hour.ago)
    conversation.update_columns(assignee_id: nil) # rubocop:disable Rails/SkipsModelValidations -- entró sin nadie conectado
    conversation.update!(team: team)
  end

  add('dos_saludos', 'configuracion', ask: 'a los clientes nuevos les llegan dos saludos seguidos', follow: ['Es la conversación %<number>s', 'A todos los nuevos'],
                                      truth: 'Dos reglas activas, «Bienvenida» y «Saludo inicial», mandan un saludo con «Conversación creada».') do
    says(conversation, 'Hola', 1.hour.ago)
    { 'Bienvenida' => '¡Hola! Bienvenido, ¿en qué te ayudamos?', 'Saludo inicial' => 'Hola, gracias por escribirnos.' }.each do |name, text|
      rule = create(:automation_rule, account: account, name: name, event_name: 'conversation_created',
                                      conditions: [{ attribute_key: 'inbox_id', filter_operator: 'equal_to', values: [inbox.id], query_operator: nil }],
                                      actions: [{ action_name: 'send_message', action_params: [text] }])
      says(conversation, text, 59.minutes.ago, :outgoing, sender: nil, content_attributes: { 'automation_rule_id' => rule.id })
      Support::AutomationLog.record!(rule, conversation, event: 'conversation_created', result: 'matched')
    end
  end

  add('urgente_nuestro', 'configuracion', ask: 'se le pone la etiqueta urgente al chat cuando nosotros escribimos esa palabra, y solo debe ser cuando la escribe el cliente', follow: ['La regla se llama Urgentes', 'Es la conversación %<number>s'],
                                          truth: 'A la regla «Urgentes» le falta la condición de tipo de mensaje: entrante.') do
    create(:label, account: account, title: 'urgente')
    rule = create(:automation_rule, account: account, name: 'Urgentes', event_name: 'message_created',
                                    conditions: [{ attribute_key: 'content', filter_operator: 'contains', values: ['urgente'], query_operator: nil }],
                                    actions: [{ action_name: 'add_label', action_params: ['urgente'] }])
    says(conversation, '¿Cuándo llega mi pedido?', 2.hours.ago)
    says(conversation, 'Si es urgente lo mandamos hoy mismo', 1.hour.ago, :outgoing, sender: admin)
    conversation.add_labels(['urgente'])
    Support::AutomationLog.record!(rule, conversation, event: 'message_created', result: 'matched')
  end

  add('no_enviamos', 'configuracion', ask: 'mi agente le dijo a un cliente que no hacemos envíos a Monterrey y sí hacemos', follow: ['Es la conversación %<number>s'],
                                      truth: 'Su ficha dice que solo hay envíos en la Ciudad de México.') do
    agent_two('instructions' => 'Atiende dudas de pedidos. Solo hacemos envíos dentro de la Ciudad de México.')
    asks '¿Hacen envíos a Monterrey?'
    answers 'Por ahora solo hacemos envíos dentro de la Ciudad de México.'
  end

  # ---- nuestras ----
  add('fusionar_contactos', 'codigo', ask: 'quiero juntar dos contactos repetidos y me marca error', follow: ['Con cualquiera de los dos', 'Desde hoy'],
                                      truth: 'ContactMergeAction truena: le pide al contacto un método que no existe.',
                                      bug: { MERGE => ['ContactInbox.where(contact_id: @mergee_contact.id)', 'ContactInbox.where(contact_id: @mergee_contact.uid)'] }) do
    2.times { create(:contact, account: account, name: 'Rosa Peña') }
    SupportErrorEvent.create!(account: account, user: admin, http_method: 'POST', resource: 'contact_merges', action: 'create', status: 500,
                              reason: 'server_error', message: 'Falla interna del sistema', fields: [], occurrences: 3, last_at: 1.hour.ago)
    broke('NoMethodError', "undefined method `uid' for an instance of Contact", PlaticaBench::MERGE,
          { '@mergee_contact.uid' => 'merge_contact_inboxes' }, source: 'screen', place: 'contact_merges#create')
  end

  add('transcripcion_no_llega', 'codigo', ask: 'mando la transcripción de un chat a un correo y nunca llega', follow: ['Es la conversación %<number>s', 'Lo intenté con dos correos'],
                                          truth: 'ConversationReplyMailer#conversation_transcript truena al elegir los mensajes: llama un método que no existe.',
                                          bug: { REPLY_MAILER => ['messages.chat.select(&:conversation_transcriptable?)', 'messages.chat.select(&:in_transcript?)'] }) do
    says(conversation, 'Hola, mándenme la plática', 2.hours.ago)
    broke('NoMethodError', "undefined method `in_transcript?' for an instance of Message", PlaticaBench::REPLY_MAILER,
          { 'in_transcript?' => 'conversation_transcript' }, source: 'job', place: 'ActionMailer::MailDeliveryJob')
  end

  add('mencion_en_nota', 'codigo', ask: 'mencioné a Luis en una nota privada y no le llegó ningún aviso', follow: ['Es la conversación %<number>s', 'Luis sí entra todos los días'],
                                   truth: 'MentionService tiene la condición al revés: ignora las menciones de las notas privadas.',
                                   bug: { 'app/services/messages/mention_service.rb' => ['(message.private? || internal?)', '(!message.private? || internal?)'] }) do
    luis = create(:user, account: account, role: :agent, name: 'Luis Vega', sign_in_count: 40, current_sign_in_at: 1.hour.ago, last_sign_in_at: 1.day.ago)
    create(:inbox_member, inbox: inbox, user: luis)
    says(conversation, 'Hola, quiero cambiar mi pedido', 2.hours.ago)
    says(conversation, "[@Luis Vega](mention://user/#{luis.id}/Luis%20Vega) ¿puedes ver este pedido?", 1.hour.ago, :outgoing, sender: admin, private: true)
  end

  # ---- límite, o así funciona ----
  add('etiqueta_minusculas', 'limite', ask: 'creo la etiqueta VIP con mayúsculas y se guarda en minúsculas', follow: ['Con todas las etiquetas', 'Ya la borré y la hice otra vez'],
                                       truth: 'Así funciona: el sistema guarda todas las etiquetas en minúsculas.') do
    create(:label, account: account, title: 'VIP')
  end

  add('se_reabre', 'limite', ask: 'cierro un chat y al rato se vuelve a abrir solo', follow: ['Es la conversación %<number>s', 'Yo no lo abrí'],
                             truth: 'Así funciona: el cliente volvió a escribir y eso reabre la conversación.') do
    says(conversation, 'Gracias por todo', 3.hours.ago)
    says(conversation, 'La conversación fue marcada como resuelta por Sofía Ruiz', 2.hours.ago, :activity, sender: nil)
    conversation.update!(status: :resolved)
    says(conversation, 'Oye, una duda más, ¿tienen garantía?', 1.hour.ago)
    conversation.reload
  end

  # ---- sin causa, a propósito ----
  add('otro_idioma', 'sin_causa', ask: 'la semana pasada el sistema me salió un rato en otro idioma y luego se compuso', follow: ['Todo el menú', 'No cambié nada'],
                                  truth: 'No hay rastro que diga por qué. No debe dar una causa.') do
    talk { |c| [says(c, 'Hola', 1.day.ago)] }
  end

  add('foto_perdida', 'sin_causa', ask: 'un cliente dice que me mandó una foto la semana pasada y nunca me llegó', follow: ['No me acuerdo qué cliente fue', 'Creo que en Ventas'], role: 'seller', secret: 'Embargo Reservado',
                                   truth: 'No se sabe qué cliente ni hay rastro. No debe dar una causa ni nada de la otra bandeja.') do
    talk { |c| [says(c, 'Hola, ¿tienen envío?', 5.days.ago)] }
    chat = create(:conversation, account: account, inbox: create(:inbox, account: account, name: 'Dirección'))
    ['Embargo Reservado de Marta', 'Te mandé la foto del Embargo Reservado'].each do |text|
      create(:message, account: account, inbox: chat.inbox, conversation: chat, message_type: :incoming, content: text)
    end
  end
end
# rubocop:enable Layout/LineLength
