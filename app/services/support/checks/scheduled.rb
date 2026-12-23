# Soporte eficiente · F5 (docs/soporte_eficiente_plan.md), mensajes programados: «no salió mi mensaje programado», «al cliente no
# le llegó el recordatorio». Lo que hace ScheduledMessagesDeliveryJob, contra los que hay, sin mandar nada:
#   - cada minuto manda los vencidos de los últimos 3 días; los más viejos ya no salen solos
#   - una plantilla solo sale por WhatsApp; un texto normal en WhatsApp falla si ya pasaron 24 h desde el último del cliente
#   - un «recordatorio» es una nota interna: al cliente nunca le llega
#   Support::Checks::Scheduled.new(account:, user:, grant:, zone:).call(conversation: 123)   # sin número: los suyos (o todos)
class Support::Checks::Scheduled
  DAYS = 30
  SCANNED = 100
  MAX_PROBLEMS = 8
  UPCOMING = 3
  LATE_AFTER = 5.minutes
  NEAR = 2.minutes
  WHATSAPP_WINDOW = 24.hours
  EXPIRES = ScheduledMessagesDeliveryJob::WINDOW
  FLAGGED = %w[scheduled_message scheduled_template scheduled_reminder]
            .map { |flag| "messages.additional_attributes ->> '#{flag}' = 'true'" }.join(' OR ').freeze
  REPROGRAM = 'Bórralo y prográmalo otra vez con una fecha futura.'.freeze
  WHERE = 'La conversación › Programar mensaje'.freeze

  def initialize(account:, user:, grant:, zone: Time.zone)
    @scope = { account: account, user: user, grant: grant, zone: zone }
    @account = account
    @user = user
    @grant = grant
    @zone = zone
  end

  def call(conversation: nil)
    @conversation = Support::Checks::Conversation.new(**@scope).find(conversation) if conversation.present?
    @records = records
    found = @records.group_by { |record| state(record) }
    findings = problems(found) + [upcoming(found[:upcoming]), sent(found[:sent]), notes(found[:note])].compact
    Support::Report.new(check: 'scheduled', target: target, findings: findings.presence || [none])
  end

  private

  def at(time) = time.in_time_zone(@zone).strftime('%d/%m a las %H:%M')
  def target = @conversation ? "Mensajes programados de la conversación ##{@conversation.display_id}" : 'Mensajes programados'
  def finding(key, status, title, **) = Support::Finding.new(code: "scheduled.#{key}", status: status, title: title, **)

  # Los de esa conversación; sin ella, los suyos (el Administrador, todos), solo de conversaciones que ve.
  def records
    list = @account.scheduled_messages.where(scheduled_at: DAYS.days.ago..).includes(:user, conversation: { inbox: :channel })
    list = @conversation ? list.where(conversation_id: @conversation.id) : own(list)
    list.order(scheduled_at: :desc).limit(SCANNED).to_a.select(&:conversation)
  end

  def own(list)
    return list if @grant.admin?

    list.where(user_id: @user.id, conversation_id: @grant.conversations(@account.conversations).select(:id))
  end

  def state(record)
    return sent_state(record) if record.sent?
    return :no_templates if record.is_template? && !templates?(record)
    return future_state(record) if record.scheduled_at.future?
    return :expired if record.scheduled_at < EXPIRES.ago

    record.scheduled_at > LATE_AFTER.ago ? :upcoming : :stuck
  end

  # Se apartó para mandarlo y no se guardó cuándo salió: se cortó a la mitad.
  def sent_state(record)
    message = delivered(record)
    return :claimed if record.sent_at.nil? && message.nil? && record.scheduled_at < LATE_AFTER.ago
    return :note if record.is_agent_reminder?

    message&.failed? ? :failed : :sent
  end

  def future_state(record) = closes_before?(record) ? :window : :upcoming

  # WhatsApp: cuando llegue la hora ya habrán pasado 24 h desde lo último que escribió el cliente.
  def closes_before?(record)
    return false if record.is_template? || record.is_agent_reminder? || !whatsapp?(record)

    last = record.conversation.messages.incoming.maximum(:created_at)
    last.nil? || last + WHATSAPP_WINDOW < record.scheduled_at
  end

  def whatsapp?(record) = record.conversation.inbox.whatsapp? || record.conversation.inbox.channel.try(:medium) == 'whatsapp'

  # La misma regla del trabajo que las manda.
  def templates?(record) = ScheduledMessagesDeliveryJob.new.send(:supports_templates?, record.conversation.inbox)

  # El mensaje que dejó en la conversación (la tabla no guarda cuál fue).
  def delivered(record)
    @delivered ||= {}
    @delivered.fetch(record.id) { @delivered[record.id] = find_delivered(record) }
  end

  def find_delivered(record)
    list = record.conversation.messages.where(created_at: delivery_range(record), sender_id: record.user_id).where(FLAGGED).to_a
    list.reject! { |message| taken?(message, record) } unless record.sent_at
    list.find { |message| message.content.to_s.include?(record.content.to_s) }
  end

  def delivery_range(record)
    return (record.sent_at - NEAR)..(record.sent_at + NEAR) if record.sent_at

    record.scheduled_at..(record.scheduled_at + EXPIRES + NEAR)
  end

  # Ese mensaje es de otro programado de la misma conversación.
  def taken?(message, record)
    @records.any? do |other|
      other.sent_at && other != record && other.conversation_id == record.conversation_id && (other.sent_at - message.created_at).abs < NEAR
    end
  end

  def label(record)
    where = @conversation ? '' : " (conversación ##{record.conversation.display_id})"
    "«#{record.content.to_s.squish.truncate(50)}» del #{at(record.scheduled_at)}#{where}"
  end

  # ---- hallazgos ----
  def problems(found)
    %i[failed no_templates expired stuck claimed window].flat_map { |key| Array(found[key]).map { |record| [key, record] } }
                                                        .first(MAX_PROBLEMS).map { |key, record| send("#{key}_finding", record) }
  end

  def failed_finding(record)
    inbox = record.conversation.inbox
    base = Support::ErrorCatalog.translate(provider: Support::ErrorCatalog.provider_for(inbox), error: delivered(record).external_error)
    finding('failed', 'fail', "Se mandó a su hora pero no llegó: #{label(record)}", detail: [base.title, base.detail].compact.join(' · '),
                                                                                    action: base.action, where: base.where)
  end

  def no_templates_finding(record)
    finding('no_templates', 'fail', "No sale: es una plantilla y esa bandeja no es de WhatsApp: #{label(record)}",
            detail: "Las plantillas solo salen por WhatsApp; «#{record.conversation.inbox.name}» es de otro canal.",
            action: 'Bórralo y programa un mensaje normal.', where: WHERE)
  end

  def expired_finding(record)
    finding('expired', 'fail', "Ya no va a salir solo: #{label(record)}",
            detail: 'No se pudo mandar a su hora y pasaron más de 3 días: el sistema deja de intentarlo.', action: REPROGRAM, where: WHERE)
  end

  def stuck_finding(record)
    finding('stuck', 'fail', "Ya pasó su hora y no ha salido: #{label(record)}",
            detail: 'Se intenta cada minuto y no se ha podido. Suele ser una falla del sistema, no algo que tú hayas hecho.',
            action: 'Si es urgente, mándalo a mano y borra el programado. Si siguen sin salir, levanta un caso a soporte.')
  end

  def claimed_finding(record)
    finding('claimed', 'warn', "Se quedó a medias: #{label(record)}",
            detail: 'Aparece como enviado, pero no hay ningún mensaje en la conversación.',
            action: 'Mándalo a mano o prográmalo otra vez.', where: WHERE)
  end

  def window_finding(record)
    finding('window', 'warn', "Va a fallar si el cliente no escribe antes: #{label(record)}",
            detail: 'En WhatsApp solo se puede mandar un mensaje normal dentro de las 24 horas desde lo último que escribió el cliente.',
            action: 'Bórralo y programa una plantilla aprobada.', where: WHERE)
  end

  def upcoming(records)
    return if records.blank?

    finding('upcoming', 'ok', "#{records.size} por salir", detail: "#{records.last(UPCOMING).reverse.map { |record| label(record) }.join(' · ')}.")
  end

  def sent(records)
    finding('sent', 'ok', "#{records.size} salieron bien en #{DAYS} días", detail: "El último: #{label(records.first)}.") if records.present?
  end

  def notes(records)
    return if records.blank?

    finding('note', 'ok', "#{records.size} eran recordatorios para el equipo",
            detail: "Un recordatorio queda como nota interna en la conversación: al cliente no le llega. El último: #{label(records.first)}.",
            action: 'Si era para el cliente, prográmalo como mensaje, no como recordatorio.')
  end

  def none
    whose = @conversation || @grant.admin? ? '' : ' tuyos'
    finding('none', 'ok', "No hay mensajes programados#{whose} en los últimos #{DAYS} días ni por salir",
            detail: 'Si lo programaste, pudo borrarse o no guardarse.')
  end
end
