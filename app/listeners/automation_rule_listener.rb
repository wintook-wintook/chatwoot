class AutomationRuleListener < BaseListener
  def conversation_updated(event)
    return if performed_by_automation?(event)

    conversation = event.data[:conversation]
    account = conversation.account
    changed_attributes = event.data[:changed_attributes]

    return unless rule_present?('conversation_updated', account)

    rules = current_account_rules('conversation_updated', account)

    rules.each { |rule| run_rule(rule, conversation, { changed_attributes: changed_attributes }, 'conversation_updated') }
  end

  def conversation_created(event)
    return if performed_by_automation?(event)

    conversation = event.data[:conversation]
    account = conversation.account
    changed_attributes = event.data[:changed_attributes]

    return unless rule_present?('conversation_created', account)

    rules = current_account_rules('conversation_created', account)

    rules.each { |rule| run_rule(rule, conversation, { changed_attributes: changed_attributes }, 'conversation_created') }
  end

  def conversation_opened(event)
    return if performed_by_automation?(event)

    conversation = event.data[:conversation]
    account = conversation.account
    changed_attributes = event.data[:changed_attributes]

    return unless rule_present?('conversation_opened', account)

    rules = current_account_rules('conversation_opened', account)

    rules.each { |rule| run_rule(rule, conversation, { changed_attributes: changed_attributes }, 'conversation_opened') }
  end

  def message_created(event)
    message = event.data[:message]

    return if ignore_message_created_event?(event)

    account = message.try(:account)
    changed_attributes = event.data[:changed_attributes]

    return unless rule_present?('message_created', account)

    rules = current_account_rules('message_created', account)

    rules.each do |rule|
      run_rule(rule, message.conversation, { message: message, changed_attributes: changed_attributes }, 'message_created')
    end
  end

  # Evalúa la regla, corre sus acciones si se cumple y deja la bitácora para el agente de soporte (F13).
  # `try`: la bitácora es un extra; si el servicio no trae el dato (p. ej. dobles en pruebas), queda sin él.
  def run_rule(rule, conversation, options, event_name)
    filter = ::AutomationRules::ConditionsFilterService.new(rule, conversation, options)
    matched = filter.perform.present?
    failures = []
    if matched
      actions = ::AutomationRules::ActionService.new(rule, conversation.account, conversation)
      actions.perform
      failures = actions.try(:failures) || []
    end
    Support::AutomationLog.record!(rule, conversation, event: event_name, result: filter.try(:outcome) || (matched ? 'matched' : 'no_match'),
                                                       failures: failures, error: filter.try(:error))
  end

  def rule_present?(event_name, account)
    return if account.blank?

    current_account_rules(event_name, account).any?
  end

  def current_account_rules(event_name, account)
    AutomationRule.where(
      event_name: event_name,
      account_id: account.id,
      active: true
    )
  end

  def performed_by_automation?(event)
    event.data[:performed_by].present? && event.data[:performed_by].instance_of?(AutomationRule)
  end

  def ignore_message_created_event?(event)
    message = event.data[:message]
    performed_by_automation?(event) || message.activity? || message.voice_call? # diag/llamadas_whatsapp
  end
end
