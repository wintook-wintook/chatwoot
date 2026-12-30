# Agente de soporte · capa ④ «¿es falla nuestra?» (docs/agente_soporte_plan.md F7). D11: se le dice al usuario, en
# palabras sencillas, que no es algo que él hizo.
#   Support::Checks::System.new(account:, user:, grant:, zone:).call(inbox_id: nil, hours: 24)
# Revisa:
#   colas de trabajo (Sidekiq): detenidas, una cola que nadie atiende, o atrasadas (lo que espera en cada una, en palabras) ·
#   errores del servidor (500) que se repiten en la cuenta (Support::ErrorEvents, capa ③) y si también les pasa a otras
#   empresas · el reparto automático de las bandejas que ve (cola de turnos desacomodada, conversaciones sin asignar y
#   nadie en línea) · los correos del sistema (sin servidor de correo configurado no salen avisos ni invitaciones) ·
#   la IA que presta Kontrolya (Kontrolya::AiHealth 'platform').
class Support::Checks::System
  # Qué se atrasa si se atrasa cada cola.
  QUEUES = {
    'critical' => 'los mensajes que entran y salen', 'high' => 'los mensajes que entran y salen',
    'medium' => 'los avisos y la actividad de las conversaciones', 'default' => 'las respuestas de la IA y las tareas del sistema',
    'campaign_dispatch' => 'los envíos de campañas', 'mailers' => 'los correos del sistema', 'low' => 'las tareas de fondo',
    'scheduled_jobs' => 'las tareas programadas'
  }.freeze
  LATE = 5.minutes
  VERY_LATE = 15.minutes
  REPEATED = 3
  UNASSIGNED_AFTER = 10.minutes
  SENDMAIL = '/usr/sbin/sendmail'.freeze

  def initialize(account:, user:, grant:, zone: Time.zone)
    @account = account
    @user = user
    @grant = grant
    @zone = zone
  end

  # Sin sendmail los correos del sistema (avisos, invitaciones, contraseña) no salen. También lo usa Checks::Access (F17).
  def self.mail_down? = ActionMailer::Base.delivery_method == :sendmail && !File.executable?(SENDMAIL)

  # mail: false deja fuera los correos del sistema (avisos, invitaciones) cuando el problema no va de eso: no afectan
  # bandejas ni campañas y, si se dicen siempre, tapan la causa real (F11).
  def call(inbox_id: nil, hours: 24, mail: true)
    @since = hours.to_i.clamp(1, 24 * 14).hours.ago
    findings = queue_findings + server_error_findings + assignment_findings(inbox_id) + [(mail_finding if mail), ai_finding]
    findings = findings.compact
    findings = [Support::Finding.new(code: 'system.ok', status: 'ok', title: 'No vemos fallas del sistema')] if findings.none?(&:problem?)
    Support::Report.new(check: 'system', target: 'Fallas del sistema', findings: findings)
  end

  private

  def ours(code, status, title, detail: nil, fix: nil)
    Support::Finding.new(code: code, status: status, title: title, detail: detail, fix: fix,
                         action: 'No es algo que tú hayas hecho: lo revisamos nosotros. Si te urge, levanta un caso a soporte.')
  end

  def openai_down
    return unless SupportInternalError.where(account_id: @account.id,
                                             last_at: Support::ProviderOutage::WINDOW.ago..).exists?("error_class ~ 'OpenAI HTTP 5'")

    Support::ProviderOutage.finding('openai', zone: @zone)
  end

  # ---- colas de trabajo ----
  def queue_findings
    processes = Sidekiq::ProcessSet.new.to_a
    if processes.empty?
      return [ours('system.queue.stopped', 'fail', 'El sistema que procesa los envíos está detenido',
                   detail: 'Mientras tanto no salen mensajes, no contesta la IA y no corren las campañas.')]
    end

    served = processes.flat_map { |process| process['queues'] }.uniq
    QUEUES.keys.filter_map { |name| queue_finding(name, served) }
  rescue StandardError => e
    [Support::Finding.new(code: 'system.queue.unknown', status: 'unknown', title: 'No se pudo revisar las colas de trabajo',
                          detail: e.class.name)]
  end

  def queue_finding(name, served)
    return ours("system.queue.#{name}.idle", 'fail', "Nadie está procesando #{QUEUES[name]}") if served.exclude?(name) && queue_size(name).positive?

    latency = Sidekiq::Queue.new(name).latency
    return if latency < LATE

    ours("system.queue.#{name}.late", latency >= VERY_LATE ? 'fail' : 'warn',
         "Vamos atrasados con #{QUEUES[name]}: unos #{(latency / 60).round} minutos",
         detail: 'Lo que hiciste sí se guardó; va a salir, pero con retraso.')
  end

  def queue_size(name) = Sidekiq::Queue.new(name).size

  # ---- errores del servidor que se repiten ----
  def server_error_findings
    rows = SupportErrorEvent.where(account_id: @account.id, status: 500.., last_at: @since..)
                            .group(:resource, :action).sum(:occurrences)
    rows.select { |_, count| count >= REPEATED }.sort_by { |_, count| -count }.first(5).map do |(resource, action), count|
      others = SupportErrorEvent.where(resource: resource, action: action, status: 500.., last_at: @since..)
                                .where.not(account_id: @account.id).distinct.count(:account_id)
      ours("system.server_error.#{resource}.#{action}", 'fail',
           "Falla del sistema al #{Support::ScreenTexts.action_label(resource, action)}: se ha repetido #{count} veces",
           detail: ('También les pasa a otras empresas.' if others.positive?))
    end
  end

  # ---- reparto automático ----
  def assignment_findings(inbox_id)
    scope = visible_inboxes.where(enable_auto_assignment: true)
    scope = scope.where(id: inbox_id) if inbox_id.present?
    scope.flat_map { |inbox| inbox_assignment(inbox) }
  end

  def visible_inboxes
    @grant.admin? ? @account.inboxes : @account.inboxes.where(id: InboxMember.where(user_id: @user.id).select(:inbox_id))
  end

  def inbox_assignment(inbox)
    findings = []
    members = inbox.inbox_members.pluck(:user_id).sort
    queue = Redis::Alfred.lrange(format(Redis::Alfred::ROUND_ROBIN_AGENTS, inbox_id: inbox.id)).map(&:to_i).sort
    if members.any? && members != queue
      findings << ours('system.assignment.queue_out_of_sync', 'warn', "El reparto automático de «#{inbox.name}» se desacomodó",
                       detail: 'La lista de turnos no coincide con los colaboradores; se acomoda sola con la siguiente conversación.',
                       fix: { key: 'reset_assignment_queue', params: { inbox_id: inbox.id } })
    end
    findings << unassigned_finding(inbox, members)
    findings.compact
  end

  # Abiertas, sin asignar y sin IA que las atienda (con IA no se reparten hasta que la IA las entrega: es lo esperado).
  def unassigned_finding(inbox, members)
    count = inbox.conversations.where(status: :open, assignee_id: nil, created_at: @since..UNASSIGNED_AFTER.ago)
                 .where.not(id: ContactTracking.where(inbox_id: inbox.id).where.not(conversation_id: nil).select(:conversation_id))
                 .where("COALESCE(conversations.additional_attributes ->> 'ai_campaign', '') = ''").count
    return if count.zero?

    online = OnlineStatusTracker.get_available_users(@account.id).select { |_, status| status == 'online' }.keys.map(&:to_i)
    unless online.intersect?(members)
      return Support::Finding.new(code: 'system.assignment.nobody_online', status: 'warn',
                                  title: "«#{inbox.name}»: #{conversations(count)} sin asignar y nadie de la bandeja está en línea",
                                  detail: 'El reparto solo le asigna a quien está en línea; las que llegan sin nadie conectado se quedan sin dueño.',
                                  action: 'Que alguien de la bandeja se ponga «En línea» y las tome, o asígnalas a mano.')
    end

    ours('system.assignment.unassigned', 'warn', "«#{inbox.name}»: #{conversations(count)} sin asignar",
         detail: 'Hay gente en línea en la bandeja; puede ser que estaban ocupados o con el tope de conversaciones cuando llegaron.')
  end

  def conversations(count) = count == 1 ? '1 conversación' : "#{count} conversaciones"

  # ---- correos del sistema ----
  def mail_finding
    return unless self.class.mail_down?

    ours('system.mail.not_configured', 'fail', 'Los correos que manda el sistema no están saliendo',
         detail: 'Avisos, invitaciones y «olvidé mi contraseña» no llegan. Tus bandejas de correo no se ven afectadas.')
  end

  # ---- la IA que presta Kontrolya ----
  # T2: si OpenAI está fallando para todos, los agentes no contestan y no es de la cuenta.
  def ai_finding
    return openai_down unless Kontrolya::AiHealth.current(@account).to_h['cause'] == 'platform'

    ours('system.ai.platform', 'fail', 'Falló la IA que te presta Kontrolya', detail: 'Mientras tanto tus agentes IA no contestan.')
  end
end
