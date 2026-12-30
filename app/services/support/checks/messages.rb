# Agente de soporte · capa ① mensajes (docs/agente_soporte_plan.md F4): «no salen mis mensajes», «a este cliente no le
# llegó», «¿por qué falló la conversación 123?».
#   Support::Checks::Messages.new(account:, user:, grant:, zone:)
#     .call(days: 7, inbox_id: nil, contact_id: nil, conversation_id: nil)   # conversation_id = el número que ve (#123)
# Junta los mensajes que no salieron por motivo (el error del proveedor traducido con Support::ErrorCatalog), el más
# repetido primero: cuántos, el último, en qué bandejas y en qué conversaciones (sus números). Avisa también de los
# mensajes de WhatsApp que se quedaron «enviándose» (nunca salieron ni dieron error: suele ser falla nuestra).
# Solo lo que la persona ve (bandejas donde está y conversaciones de su rol). D7: no nombra clientes; si se pregunta
# por uno (contact_id), filtra por él.
class Support::Checks::Messages
  include Assistant::ToolScopes # contacts como los ve en pantalla

  DEFAULT_DAYS = 7
  MAX_DAYS = 30
  MAX_GROUPS = 8
  SCANNED = 500
  EXAMPLES = 3
  STUCK_AFTER = 15.minutes

  def initialize(account:, user:, grant:, zone: Time.zone)
    @account = account
    @user = user
    @grant = grant
    @zone = zone
  end

  def call(days: DEFAULT_DAYS, inbox_id: nil, contact_id: nil, conversation_id: nil)
    @days = days.to_i.clamp(1, MAX_DAYS)
    scope = filtered(base_scope, inbox_id, contact_id, conversation_id)
    findings = provider_findings(scope) + failed_findings(scope)
    findings << stuck_finding(scope)
    findings.compact!
    findings = [none] if findings.empty?
    Support::Report.new(check: 'message', target: target_text, findings: findings)
  end

  private

  # Por el índice de cuenta + fecha + tipo; luego lo que la persona ve.
  def base_scope
    Message.where(account_id: @account.id, created_at: @days.days.ago.., message_type: :outgoing, private: false)
           .where(inbox_id: visible_inboxes.select(:id))
           .where(conversation_id: @grant.conversations(@account.conversations).select(:id))
  end

  def visible_inboxes
    @grant.admin? ? @account.inboxes : @account.inboxes.where(id: InboxMember.where(user_id: @user.id).select(:inbox_id))
  end

  def filtered(scope, inbox_id, contact_id, conversation_id)
    if inbox_id.present?
      @inbox = visible_inboxes.find_by(id: inbox_id) || raise(ArgumentError, 'Esa bandeja no existe o no estás en ella.')
      scope = scope.where(inbox_id: @inbox.id)
    end
    scope = scope.where(conversation_id: @account.conversations.where(contact_id: contacts.find(contact_id).id).select(:id)) if contact_id.present?
    if conversation_id.present?
      @conversation = @account.conversations.find_by(display_id: conversation_id) || raise(ArgumentError, 'No encontré esa conversación.')
      scope = scope.where(conversation_id: @conversation.id)
    end
    scope
  end

  def target_text
    return "Conversación ##{@conversation.display_id}" if @conversation
    return "Mensajes de «#{@inbox.name}»" if @inbox

    'Tus mensajes'
  end

  # T2 (docs/dali_terceros_y_correo_plan.md §4): si hace poco falló el servicio del proveedor, ¿es general?
  def provider_findings(scope)
    recent = scope.where(status: :failed, created_at: Support::ProviderOutage::WINDOW.ago..).includes(:inbox).limit(SCANNED)
    providers = recent.filter_map do |message|
      provider = Support::ErrorCatalog.provider_for(message.inbox)
      provider if Support::ProviderOutage.service_fault?(provider, message.external_error)
    end
    providers.uniq.filter_map { |provider| Support::ProviderOutage.finding(provider, zone: @zone) }.uniq(&:code)
  end

  def failed_findings(scope)
    failed = scope.where(status: :failed).order(created_at: :desc).limit(SCANNED)
                  .select(:id, :inbox_id, :conversation_id, :created_at, :content_attributes).to_a
    return [] if failed.empty?

    load_names(failed)
    groups = failed.group_by { |message| translate(message).code }
    groups.values.sort_by { |messages| -messages.size }.first(MAX_GROUPS).map { |messages| group_finding(messages) }
  end

  def load_names(failed)
    @inboxes = @account.inboxes.where(id: failed.map(&:inbox_id).uniq).index_by(&:id)
    @numbers = @account.conversations.where(id: failed.map(&:conversation_id).uniq).pluck(:id, :display_id).to_h
  end

  def translate(message)
    @translated ||= {}
    @translated[message.id] ||= Support::ErrorCatalog.translate(provider: Support::ErrorCatalog.provider_for(@inboxes[message.inbox_id]),
                                                                error: message.external_error)
  end

  def group_finding(messages)
    base = translate(messages.first)
    Support::Finding.new(**base.to_h.symbolize_keys, detail: [base.detail, group_summary(messages)].compact.join(' · '),
                                                     fix: retry_fix(base, messages))
  end

  # A2 (F20): si fue algo pasajero, Dali ofrece volver a mandarlos (Support::Fixes::RetryMessages).
  def retry_fix(base, messages)
    return unless Support::ErrorCatalog.retryable?(base.code)

    { key: 'retry_messages', params: { message_ids: messages.first(Support::Fixes::RetryMessages::MAX).map(&:id) } }
  end

  # «3 mensajes, el último el 21/12 a las 10:05 · en «Ventas» · conversaciones #12, #15»
  def group_summary(messages)
    count = messages.size
    names = listed(messages.filter_map { |message| @inboxes[message.inbox_id]&.name }) { |name| "«#{name}»" }
    numbers = listed(messages.filter_map { |message| @numbers[message.conversation_id] }) { |number| "##{number}" }
    ["#{count} #{count == 1 ? 'mensaje' : 'mensajes'}, el último el #{at(messages.first.created_at)}",
     names && "en #{names}", numbers && "conversaciones #{numbers}"].compact.join(' · ')
  end

  def listed(values, &)
    values.uniq.first(EXAMPLES).map(&).join(', ').presence
  end

  # WhatsApp: el mensaje nace «enviándose» y cambia cuando Meta lo acepta (Messages::MessageBuilder). Si sigue así, no salió.
  def stuck_finding(scope)
    count = scope.where(status: :progress).where(created_at: ...STUCK_AFTER.ago).count
    return if count.zero?

    Support::Finding.new(code: 'message.stuck', status: 'warn',
                         title: "#{count} #{count == 1 ? 'mensaje se quedó' : 'mensajes se quedaron'} «enviándose»",
                         detail: 'No salieron ni dieron error: suele ser una falla del sistema (la cola de envíos), no tuya.',
                         action: 'Si en unos minutos siguen así, levanta un caso a soporte.')
  end

  def none
    Support::Finding.new(code: 'message.none_failed', status: 'ok', title: "Ningún mensaje dejó de salir en los últimos #{@days} días",
                         detail: 'Si el cliente dice que no le llegó, revisa que su número o correo estén bien escritos.')
  end

  def at(time) = time.in_time_zone(@zone).strftime('%d/%m a las %H:%M')
end
