class ReportingEventListener < BaseListener
  include ReportingEventHelper

  # Informes (2026-12-07): reglas en Reports::AttentionRules — sin chat interno, la resolución desde que el cliente volvió
  # a escribir, la primera respuesta desde el primer mensaje del cliente y lo de la IA aparte.
  def conversation_resolved(event)
    conversation = extract_conversation_and_account(event)[0]
    return if Reports::AttentionRules.internal?(conversation)

    start = Reports::AttentionRules.resolution_start(conversation, conversation.updated_at)
    reporting_event = ReportingEvent.new(
      name: 'conversation_resolved',
      value: conversation.updated_at.to_i - start.to_i,
      value_in_business_hours: business_hours(conversation.inbox, start, conversation.updated_at),
      account_id: conversation.account_id,
      inbox_id: conversation.inbox_id,
      user_id: conversation.assignee_id,
      conversation_id: conversation.id,
      event_start_time: start,
      event_end_time: conversation.updated_at
    )

    create_bot_resolved_event(conversation, reporting_event)
    reporting_event.save!
  end

  def first_reply_created(event)
    message = extract_message_and_account(event)[0]
    conversation = message.conversation
    return if Reports::AttentionRules.internal?(conversation)

    start = first_reply_start(conversation, message)
    return if start.nil? # la conversación la empezamos nosotros: no hay primera respuesta

    save_response('first_response', message, start, message.sender_id)
  end

  def reply_created(event)
    message = extract_message_and_account(event)[0]
    return if Reports::AttentionRules.internal?(message.conversation)

    responder = message.sender_type == 'User' ? message.sender_id : message.conversation.assignee_id
    save_response('reply_time', message, event.data[:waiting_since], responder)
  end

  def conversation_bot_handoff(event)
    conversation = extract_conversation_and_account(event)[0]

    # check if a conversation_bot_handoff event exists for this conversation
    bot_handoff_event = ReportingEvent.find_by(conversation_id: conversation.id, name: 'conversation_bot_handoff')
    return if bot_handoff_event.present?

    time_to_handoff = conversation.updated_at.to_i - conversation.created_at.to_i

    reporting_event = ReportingEvent.new(
      name: 'conversation_bot_handoff',
      value: time_to_handoff,
      value_in_business_hours: business_hours(conversation.inbox, conversation.created_at, conversation.updated_at),
      account_id: conversation.account_id,
      inbox_id: conversation.inbox_id,
      user_id: conversation.assignee_id,
      conversation_id: conversation.id,
      event_start_time: conversation.created_at,
      event_end_time: conversation.updated_at
    )
    reporting_event.save!
  end

  private

  # Con traspaso del bot, desde el traspaso; si no, desde el primer mensaje del cliente.
  def first_reply_start(conversation, message)
    handoff = ReportingEvent.where(conversation_id: conversation.id, name: 'conversation_bot_handoff').last
    handoff&.event_end_time || Reports::AttentionRules.customer_start(conversation, after: nil, before: message.created_at)
  end

  # Lo que contestó un agente de IA va con otro nombre y sin usuario: no es de la persona con cuyo usuario se guardó.
  def save_response(name, message, start, user_id)
    message = message.reload
    conversation = message.conversation
    ai = Reports::AttentionRules.ai_message?(message)
    ReportingEvent.create!(
      name: ai ? Reports::AttentionRules::AI_NAMES[name] : name,
      value: message.created_at.to_i - start.to_i,
      value_in_business_hours: business_hours(conversation.inbox, start, message.created_at),
      account_id: conversation.account_id, inbox_id: conversation.inbox_id, user_id: ai ? nil : user_id,
      conversation_id: conversation.id, event_start_time: start, event_end_time: message.created_at
    )
  end

  def create_bot_resolved_event(conversation, reporting_event)
    return unless conversation.inbox.active_bot?
    # We don't want to create a bot_resolved event if there is user interaction on the conversation
    return if conversation.messages.exists?(message_type: :outgoing, sender_type: 'User')

    bot_resolved_event = reporting_event.dup
    bot_resolved_event.name = 'conversation_bot_resolved'
    bot_resolved_event.save!
  end
end
