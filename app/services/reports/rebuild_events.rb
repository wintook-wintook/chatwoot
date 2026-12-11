# frozen_string_literal: true

# Informes de conversaciones (2026-12-07): recalcula los tiempos de atención de los últimos días con las reglas de
# Reports::AttentionRules, para que el histórico no quede mezclado con la regla vieja (primera respuesta desde que se
# creó la conversación, la IA a nombre de una persona, el chat interno contado, la resolución desde el principio).
#
#   Reports::RebuildEvents.new(account, since: 90.days.ago).call   → { responses: 120, resolutions: 30 }
#   rake reports:rebuild_attention[90]                            (todas las cuentas; una vez al desplegar)
#
# Vuelve a armar primera respuesta y tiempo de respuesta leyendo los mensajes (como si llegaran uno a uno) y corrige
# el inicio de cada resolución. No toca lo que no es de tiempos (traspasos del bot, resoluciones del bot).
class Reports::RebuildEvents
  include ReportingEventHelper

  NAMES = (Reports::AttentionRules::RESPONSE_NAMES + Reports::AttentionRules::AI_NAMES.values).freeze
  COLUMNS = %i[message_type created_at sender_type sender_id content_attributes additional_attributes].freeze

  def initialize(account, since:)
    @account = account
    @since = since
  end

  def call
    ReportingEvent.transaction do
      ReportingEvent.where(account_id: @account.id, inbox_id: internal_ids).delete_all
      ReportingEvent.where(account_id: @account.id, name: NAMES, created_at: @since..).delete_all
      { responses: rebuild_responses, resolutions: rebuild_resolutions }
    end
  end

  private

  def internal_ids
    @internal_ids ||= Reports::AttentionRules.internal_inbox_ids(@account)
  end

  def conversations
    ids = Message.unscoped.where(account_id: @account.id, created_at: @since..).select(:conversation_id)
    @account.conversations.where(id: ids).where.not(inbox_id: internal_ids).includes(:inbox)
  end

  def rebuild_responses
    count = 0
    conversations.find_each { |conversation| count += replay(conversation) }
    count
  end

  # Los mensajes en orden, con las mismas reglas que al llegar (Message#dispatch_create_events + el listener).
  def replay(conversation)
    state = { answered: false, waiting: nil, first_customer: nil, count: 0 }
    messages(conversation).each do |row|
      message = COLUMNS.zip(row).to_h
      message[:message_type] == 'incoming' ? customer_wrote(state, message) : responded(conversation, state, message)
    end
    state[:count]
  end

  def messages(conversation)
    Message.unscoped.where(conversation_id: conversation.id, private: false, message_type: %i[incoming outgoing])
           .order(:created_at, :id).pluck(*COLUMNS)
  end

  def customer_wrote(state, message)
    state[:waiting] ||= message[:created_at]
    state[:first_customer] ||= message[:created_at]
  end

  def responded(conversation, state, message)
    return unless human_response?(message)

    if state[:answered]
      return unless state[:waiting]

      save(conversation, 'reply_time', state[:waiting], message) && state[:count] += 1
    else
      state[:answered] = true
      save(conversation, 'first_response', state[:first_customer], message) && state[:count] += 1 if state[:first_customer]
    end
    state[:waiting] = nil
  end

  # Como Message#human_response?: de un usuario, sin campaña ni regla automática (la IA se guarda con un usuario).
  def human_response?(message)
    message[:sender_type] == 'User' && message[:additional_attributes].to_h['campaign_id'].blank? &&
      message[:content_attributes].to_h['automation_rule_id'].blank?
  end

  def save(conversation, name, start, message)
    return false if message[:created_at] < @since

    ai = Reports::AttentionRules.ai_message?(Message.new(content_attributes: message[:content_attributes].to_h))
    ReportingEvent.create!(
      name: ai ? Reports::AttentionRules::AI_NAMES[name] : name, account_id: @account.id, inbox_id: conversation.inbox_id,
      conversation_id: conversation.id, user_id: ai ? nil : message[:sender_id],
      value: message[:created_at].to_i - start.to_i,
      value_in_business_hours: business_hours(conversation.inbox, start, message[:created_at]),
      event_start_time: start, event_end_time: message[:created_at], created_at: message[:created_at]
    )
  end

  def rebuild_resolutions
    events = ReportingEvent.where(account_id: @account.id, name: 'conversation_resolved', created_at: @since..)
                           .where.not(event_end_time: nil).includes(conversation: :inbox)
    events.find_each.count { |event| fix_resolution(event) }
  end

  def fix_resolution(event)
    conversation = event.conversation
    return false unless conversation

    start = Reports::AttentionRules.resolution_start(conversation, event.event_end_time)
    event.update_columns(value: event.event_end_time.to_i - start.to_i, event_start_time: start, # rubocop:disable Rails/SkipsModelValidations
                         value_in_business_hours: business_hours(conversation.inbox, start, event.event_end_time))
  end
end
